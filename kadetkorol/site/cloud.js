/* Cloud adapter: login + password through Supabase Auth; no personal email collected. */
const config = window.KA_CONFIG || {};
let cloud = null;
try {
  const u = new URL(config.url);
  if (
    u.protocol === "https:" &&
    /^[a-z0-9-]+\.supabase\.co$/.test(u.hostname) &&
    /^sb_publishable_[A-Za-z0-9_-]+$/.test(config.publishableKey) &&
    window.supabase
  ) {
    cloud = window.supabase.createClient(u.origin, config.publishableKey, {
      auth: {
        persistSession: true,
        autoRefreshToken: true,
        detectSessionInUrl: false,
      },
    });
  }
} catch (_) {}
const suffix = "@players.example.com";
function loginFrom(user) {
  const email = user?.email || "";
  return email.endsWith(suffix) ? email.slice(0, -suffix.length) : null;
}
function cloudError(err) {
  const msg = String(err?.message || err || "Ошибка подключения.");
  if (/already registered|already exists/i.test(msg))
    return "Этот логин уже занят.";
  if (/invalid login credentials/i.test(msg))
    return "Неверный логин или пароль.";
  if (/rate limit|too many requests/i.test(msg))
    return "Слишком много попыток. Попробуй позже.";
  if (/email not confirmed/i.test(msg))
    return "Администратору нужно отключить подтверждение почты для игрового проекта.";
  if (/failed to fetch|network|timeout/i.test(msg))
    return "Не удалось связаться с облачной базой. Проверь интернет.";
  return msg;
}
async function api(path, data) {
  if (!cloud)
    throw new Error(
      "Облако ещё не подключено. Настрой config.js по инструкции.",
    );
  let res;
  if (path === "me") {
    const result = await cloud.auth.getSession();
    if (result.error) throw new Error(cloudError(result.error));
    return { user: loginFrom(result.data.session?.user) };
  }
  if (path === "login" || path === "register") {
    const login = data.login.trim().toLowerCase();
    if (!/^[a-z0-9_-]{3,24}$/.test(login))
      throw new Error("Логин: 3–24 латинские буквы, цифры, _ или -.");
    const credentials = { email: login + suffix, password: data.password };
    res =
      path === "register"
        ? await cloud.auth.signUp(credentials)
        : await cloud.auth.signInWithPassword(credentials);
    if (res.error) throw new Error(cloudError(res.error));
    if (!res.data.session)
      throw new Error(
        "Аккаунт создан, но вход не выполнен. Проверь настройку Confirm email в Supabase.",
      );
    return { user: loginFrom(res.data.user) };
  }
  if (path === "logout") {
    res = await cloud.auth.signOut({ scope: "local" });
    if (res.error) throw new Error(cloudError(res.error));
    return { user: null };
  }
  if (
    data?.mode === "order" &&
    ["start", "finish", "leaderboard"].includes(path)
  ) {
    res = await cloud.rpc(
      "ka_order_" + path,
      path === "start"
        ? { p_branch: data.branch }
        : path === "finish"
          ? { p_id: data.id, p_order: data.answers }
          : { p_branch: data.branch },
    );
  } else if (path === "leaderboard")
    res = await cloud.rpc("ka_branch_leaderboard", {
      p_branch: data.branch,
      p_mode: data.mode,
    });
  else if (path === "profile")
    res = await cloud.rpc("ka_branch_profile", { p_branch: data.branch });
  else if (path === "adminStatus") res = await cloud.rpc("ka_is_admin");
  else if (path === "adminPlayers")
    res = await cloud.rpc("ka_admin_players", { p_offset: data.offset });
  else if (path === "start")
    res = await cloud.rpc("ka_branch_start", {
      p_branch: data.branch,
      p_mode: data.mode,
      p_count: data.count,
    });
  else if (path === "finish")
    res = await cloud.rpc("ka_branch_finish", {
      p_id: data.id,
      p_answers: data.answers,
      p_branch: data.branch,
      p_mode: data.mode,
      p_count: data.count,
    });
  else throw new Error("Неизвестный запрос.");
  if (res.error) {
    const err = new Error(cloudError(res.error));
    err.code = res.error.code;
    throw err;
  }
  if (path === "leaderboard") {
    const real = Array.isArray(res.data) ? res.data : [];
    return {records:real.filter(r=>!r.virtual).sort((a,b)=>b.score-a.score||a.seconds-b.seconds||a.errors-b.errors).slice(0,10)};
  }
  return res.data;
}
