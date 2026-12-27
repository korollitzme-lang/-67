let flagRound = null,
  flagTimer = null,
  flagEpoch = 0,
  topEpoch = 0;
const flagImg = (code) => {
  const img = document.createElement("img");
  img.src = "https://flagcdn.com/w640/" + code.toLowerCase() + ".png";
  img.alt = "Флаг";
  img.onerror = () => {
    const span = document.createElement("span");
    span.className = "flagEmoji";
    span.textContent = [...code]
      .map((c) => String.fromCodePoint(127397 + c.charCodeAt(0)))
      .join("");
    img.replaceWith(span);
  };
  return img;
};
async function flagRPC(name, args = {}) {
  if (!cloud) throw Error("Облако недоступно");
  const r = await cloud.rpc(name, args);
  if (r.error) throw Error(cloudError(r.error));
  return r.data;
}
async function loadXP() {
  const who = user;
  try {
    const n = Number(await flagRPC("ka_xp_total"));
    if (who !== user) return;
    $("xpLevel").textContent = "Уровень " + (1 + Math.floor(n / 200));
    $("xpProgress").value = n % 200;
    $("xpText").textContent =
      n + " XP · " + (200 - (n % 200)) + " до следующего уровня";
  } catch (e) {
    if (who === user) $("xpText").textContent = "XP недоступен: " + e.message;
  }
}
async function flagTop() {
  const epoch = ++topEpoch,
    root = $("flagTop");
  root.textContent = "Загрузка рейтинга…";
  try {
    const real = await flagRPC("ka_flags_top");
    const rows = real.filter(r=>!r.virtual)
      .sort((a, b) => b.score - a.score || a.seconds - b.seconds)
      .filter(
        (r, i, a) =>
          a.findIndex(
            (x) =>
              String(x.name).toLowerCase() === String(r.name).toLowerCase(),
          ) === i,
      )
      .slice(0, 10);
    if (epoch !== topEpoch) return;
    if (!Array.isArray(rows)) throw Error("Неверный формат рейтинга");
    const table = document.createElement("table"),
      head = table.createTHead().insertRow();
    for (const t of ["№", "Игрок", "Баллы", "Время"]) {
      const th = document.createElement("th");
      th.textContent = t;
      head.append(th);
    }
    const body = table.createTBody();
    for (let i = 0; i < 10; i++) {
      const r = rows[i],
        tr = body.insertRow();
      for (const v of [
        i + 1,
        r?.name ?? "—",
        r ? `${r.score}/20` : "—",
        r ? `${r.seconds} с` : "—",
      ])
        tr.insertCell().textContent = v;
      if (r && !r.virtual) tr.cells[1].dataset.kkName = r.name;
    }
    root.replaceChildren(table);
    window.KA35?.styleRows(body);
    const note = document.createElement("p");
    note.textContent = "Только результаты игроков.";
    root.append(note);
    if (!rows.length) {
      const p = document.createElement("p");
      p.textContent = "Пока нет рекордов. Стань первым!";
      root.append(p);
    }
  } catch (e) {
    if (epoch === topEpoch)
      root.textContent =
        "Не удалось загрузить рейтинг. Проверь подключение и выполнение flags_xp.sql. " +
        e.message;
  }
}
function flagReset() {
  flagEpoch++;
  clearInterval(flagTimer);
  flagRound = null;
  $("flagSetup").hidden = false;
  $("flagOptions").replaceChildren();
  $("flagQuestion").textContent = "";
  $("flagStats").textContent = "";
  $("flagFeedback").textContent = "";
  $("flagProgress").value = 0;
}
$("flagsPlay").onclick = () => {
  platformNavigate("flags");
  flagReset();
  flagTop();
};
$("flagExit").onclick = () => {
  flagReset();
  platformNavigate("modes");
};
$("flagRefresh").onclick = flagTop;

for (const id of ["navHome", "navModes", "navProfile", "logout"])
  $(id).addEventListener("click", flagReset);
const regions = {
  EU: "AD AL AT BA BE BG BY CH CY CZ DE DK EE ES FI FR GB GR HR HU IE IS IT LI LT LU LV MC MD ME MK MT NL NO PL PT RO RS RU SE SI SK SM UA VA",
  AS: "AE AF AM AZ BD BH BN BT CN GE ID IL IN IQ IR JO JP KG KH KP KR KW KZ LA LB LK MM MN MV MY NP OM PH PK PS QA SA SG SY TH TJ TL TM TR TW UZ VN YE",
  AF: "AO BF BI BJ BW CD CF CG CI CM CV DJ DZ EG ER ET GA GH GM GN GQ GW KE KM LR LS LY MA MG ML MR MU MW MZ NA NE NG RW SC SD SL SN SO SS ST SZ TD TG TN TZ UG ZA ZM ZW",
  NA: "AG BB BS BZ CA CR CU DM DO GD GT HN HT JM KN LC MX NI PA SV TT US VC",
  SA: "AR BO BR CL CO EC GY PE PY SR UY VE",
  OC: "AU FJ FM KI MH NR NZ PG PW SB TO TV VU WS",
};
function flagLocal(region) {
  const pool =
      region === "all"
        ? Object.keys(flagCountries)
        : regions[region].split(" ");
  const mix = (a) => {
    a = [...a];
    for (let i = a.length - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1));
      [a[i], a[j]] = [a[j], a[i]];
    }
    return a;
  };
  return {
    questions: mix(pool)
      .slice(0, 20)
      .map((correct) => ({
        correct,
        options: mix([
          correct,
          ...mix(pool.filter((x) => x !== correct)).slice(0, 3),
        ]),
      })),
  };
}
async function flagStart(mode, practice = false) {
  flagReset();
  const region = $("flagRegion").value;
  const regionLabel = $("flagRegion").selectedOptions[0].textContent;
  practice = practice || region !== "all";
  const epoch = flagEpoch;
  $("flagSetup").hidden = true;
  $("flagFeedback").textContent = "Подготовка раунда…";
  try {
    const r = practice
      ? flagLocal(region)
      : await flagRPC("ka_flags_start", { p_mode: mode });
    if (epoch !== flagEpoch) return;
    if (!Array.isArray(r.questions) || !r.questions.length)
      throw Error("Нет вопросов");
    flagRound = {
      ...r,
      mode,
      practice, regionLabel,
      i: 0,
      answers: [],
      score: 0,
      start: Date.now(),
    };
    $("flagProgress").max = r.questions.length;
    flagTimer = setInterval(flagStats, 200);
    flagDraw();
  } catch (e) {
    if (epoch === flagEpoch) {
      $("flagFeedback").textContent =
        "Рейтинговая игра недоступна: " +
        e.message +
        ". Можно открыть тренировку.";
      $("flagSetup").hidden = false;
    }
  }
}
function regionNote(){
  const region=$("flagRegion").value, world=region==="all";
  $("regionNote").textContent=world
    ? "20 вопросов · Оба режима дают XP и учитываются в рейтинге."
    : "Тренировка · "+Math.min(20,regions[region].split(" ").length)+" вопросов только по выбранному региону. Для рейтинга и XP выбери «Весь мир».";
  $("flagPractice").hidden=!world;
  $("flagPractice").style.display=world?"":"none";
}
$("flagRegion").onchange=regionNote;
regionNote();
$("flagByCountry").onclick = () => flagStart("country");
$("flagByImage").onclick = () => flagStart("image");
$("flagPractice").onclick = () => flagStart("country", true);
function flagStats() {
  const r = flagRound;
  if (r)
    $("flagStats").textContent =
      `${r.regionLabel} · ${r.practice ? "Тренировка · " : ""}Вопрос ${Math.min(r.i + 1, r.questions.length)}/${r.questions.length} · Верно ${r.score} · ${Math.floor((Date.now() - r.start) / 1000)} с`;
}
function flagDraw() {
  const r = flagRound,
    q = r.questions[r.i];
  $("flagFeedback").textContent = "Выбери один вариант";
  $("flagProgress").value = r.i;
  flagStats();
  $("flagQuestion").replaceChildren();
  if (r.mode === "country")
    $("flagQuestion").textContent = "Найди флаг: " + flagCountries[q.correct];
  else $("flagQuestion").append("Какая страна?", flagImg(q.correct));
  $("flagOptions").replaceChildren();
  q.options.forEach((code) => {
    const b = document.createElement("button");
    b.dataset.code = code;
    if (r.mode === "country") b.append(flagImg(code));
    else b.textContent = flagCountries[code];
    b.onclick = () => flagAnswer(code, b);
    $("flagOptions").append(b);
  });
}
async function flagAnswer(code, b) {
  const r = flagRound;
  if (!r || r.lock) return;
  r.lock = true;
  const epoch = flagEpoch;
  r.answers.push(code);
  const correct = code === r.questions[r.i].correct;
  if (correct) r.score++;
  for (const btn of $("flagOptions").querySelectorAll("button")) {
    btn.disabled = true;
    if (btn.dataset.code === r.questions[r.i].correct)
      btn.classList.add("flagGood");
  }
  if (!correct) b.classList.add("flagBad");
  $("flagFeedback").textContent = correct
    ? "Верно!"
    : "Правильный ответ: " + flagCountries[r.questions[r.i].correct];
  await new Promise((resolve) => setTimeout(resolve, 650));
  if (epoch !== flagEpoch) return;
  r.i++;
  if (r.i < r.questions.length) {
    r.lock = false;
    flagDraw();
    return;
  }
  clearInterval(flagTimer);
  $("flagProgress").value = r.i;
  $("flagOptions").replaceChildren();
  $("flagQuestion").textContent = "Раунд завершён";
  const summary = `${r.score}/${r.questions.length} · Ошибки: ${r.questions.length - r.score}`;
  $("flagFeedback").textContent =
    summary + (r.practice ? " · Тренировка без XP" : " · Сохраняем результат…");
  try {
    if (!r.practice) {
      const d = await flagRPC("ka_flags_finish", {
        p_id: r.id,
        p_answers: r.answers,
      });
      if (epoch !== flagEpoch) return;
      $("flagFeedback").textContent =
        `${d.score}/20 · Ошибки: ${20 - d.score} · ${d.seconds} сек. · +${d.xp} XP`;
      flagTop();
      loadXP();
    }
  } catch (e) {
    if (epoch === flagEpoch)
      $("flagFeedback").textContent =
        summary + " · Результат не подтверждён сервером: " + e.message;
  }
  if (epoch === flagEpoch) {
    flagRound = null;
    $("flagSetup").hidden = false;
  }
}
