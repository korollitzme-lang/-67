/* Путь в кадеты • v35. Административные записи подтверждает сервер. */
(() => {
  "use strict";
  const panel = $("adminPanel"),
    open = $("adminOpen");
  const icons = {
    shield:
      "M12 2 3.5 5v6c0 5 4 9 8.5 11 4.5-2 8.5-6 8.5-11V5Z M8 10l2 4h4l2-4-2.6 1-1.4-2.6-1.4 2.6Z",
    users:
      "M3 20v-1a5 5 0 0 1 5-5h3a5 5 0 0 1 5 5v1 M9.5 3a4 4 0 1 0 0 8 4 4 0 1 0 0-8 M16 4a3.5 3.5 0 0 1 0 7 M18 14a5 5 0 0 1 3.5 5v1",
    virtual:
      "M4 8h16a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2v-8a2 2 0 0 1 2-2Z M12 8V4H9 M8 13v2 M16 13v2",
    book: "M4 5a2 2 0 0 1 2-2h13v18H6a2 2 0 0 1-2-2Z M4 19a2 2 0 0 1 2-2h13M8 8h7M8 12h5",
    gift: "M3 8h18v4H3ZM5 12v9h14v-9M12 8v13 M12 8C9 8 6 8 6 5a2.5 2.5 0 0 1 5-1ZM12 8c3 0 6 0 6-3a2.5 2.5 0 0 0-5-1Z",
    search: "M10.5 3a7.5 7.5 0 1 0 0 15 7.5 7.5 0 1 0 0-15M16 16l5 5",
    refresh: "M20 5v6h-6M4 19v-6h6M20 11a8 8 0 0 0-15-3M4 13a8 8 0 0 0 15 3",
    cross: "M6 6l12 12M6 18 18 6",
    right: "m9 6 6 6-6 6",
    left: "m15 6-6 6 6 6",
    coin: "M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20ZM12 7l4 5-4 5-4-5Z",
    clock: "M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20ZM12 6v6l4 2",
    plus: "M12 4v16M4 12h16",
    tick: "m4 12 5 5L20 6",
    pencil: "M5 15 17 3l4 4-12 12-6 2Z M14 6l4 4",
    settings:
      "M3 8h3m5 0h10M3 16h10m5 0h3M8.5 5.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 1 0 0-5M15.5 13.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 1 0 0-5",
    star: "M12 2l3 6.7 7.3.8-5.4 5 1.5 7.1L12 18l-6.4 3.6 1.5-7.1-5.4-5 7.3-.8Z",
  };
  const icon = (k) =>
    `<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="${icons[k]}"/></svg>`;
  const h = (v) =>
    String(v ?? "").replace(
      /[<>"'&]/g,
      (c) =>
        ({
          "<": "&lt;",
          ">": "&gt;",
          '"': "&quot;",
          "'": "&#39;",
          "&": "&amp;",
        })[c],
    );
  const hex = (v, fallback = "#ffe2a0") =>
    /^#[0-9a-f]{6}$/i.test(v) ? v : fallback;
  const num = (n) => Number(n).toLocaleString("ru-RU");
  const date = (d) =>
    d
      ? new Date(d).toLocaleString("ru-RU", {
          year: "numeric",
          month: "short",
          day: "numeric",
          hour: "2-digit",
          minute: "2-digit",
        })
      : "—";
  const frames = {
    "": "Без рамки",
    gold: "Золотая",
    ice: "Ледяная",
    violet: "Аметистовая",
    royal: "Королевская",
    aurora: "Северное сияние · эксклюзив",
    eclipse: "Затмение · эксклюзив",
  };
  const skills = ["", "Новичок", "Опытный", "Эксперт"];
  const branchLabels = { army: "Сухопутные", navy: "ВМФ", flags: "Флаги" };
  const modeLabels = {
    easy: "Лёгкий",
    hard: "Сложный",
    order: "По порядку",
    country: "Найди флаг",
    image: "Назови страну",
  };
  const gameLabels = [
    "army.easy",
    "army.hard",
    "army.order",
    "navy.easy",
    "navy.hard",
    "navy.order",
    "flags.country",
    "flags.image",
  ].map((x) => {
    const [a, b] = x.split(".");
    return branchLabels[a] + " · " + modeLabels[b];
  });
  const names = {
    coins: "Монеты",
    xp: "XP",
    title: "Титул",
    nick_color: "Цвет ника",
    title_color: "Цвет титула",
    frame: "Рамка",
    pass_to: "Доступ Royal Pass",
    skill: "Сложность",
    name: "Ник",
    enabled: "Участие",
    running: "Автозапуск",
    cap: "Лимит",
    min_minutes: "Мин. интервал",
    max_minutes: "Макс. интервал",
  };
  const actions = {
    reward: "Награды игрока",
    bot_create: "Добавлен участник",
    bot_edit: "Изменён участник",
    bot_remove: "Удалён участник",
    bot_play: "Виртуальный раунд",
    schedule: "Настройки раундов",
    block: "Блокировка",
    unblock: "Разблокировка",
    reset: "Сброс рекордов",
    delete: "Удаление аккаунта",
    clear: "Очистка рейтингов",
  };
  const tabs = {
    people: ["users", "Игроки"],
    history: ["book", "Журнал"],
    legacy: ["shield", "Статусы"],
  };
  const err = (e) => {
    const msg = String(e?.message || e || "Не удалось выполнить действие.");
    if (/PGRST202|could not find the function/i.test(msg))
      return "Обновление базы не найдено. Выполните admin_v35.sql в проекте игры и нажмите «Обновить».";
    if (/permission denied|not authorized|access denied/i.test(msg))
      return "Нет доступа. Проверьте права администратора.";
    if (/profile changed/i.test(msg)) return "Данные игрока изменились. Закрой окно, обнови список и повтори.";
    if (/invalid reward/i.test(msg)) return "Проверь сумму, рамку и титул.";
    return msg;
  };
  async function rpc(fn, args = {}) {
    if (!cloud) throw Error("Нет подключения к базе.");
    const { data, error } = await cloud.rpc(fn, args);
    if (error) throw Error((error.code||"")+" "+cloudError(error));
    return data;
  }
  const uuid = () =>
    crypto.randomUUID?.() ||
    "10000000-1000-4000-8000-100000000000".replace(/[018]/g, (c) =>
      (
        Number(c) ^
        (crypto.getRandomValues(new Uint8Array(1))[0] & (15 >> (Number(c) / 4)))
      ).toString(16),
    );
  const colorIdx = (name) =>
    Array.from(name || "?").reduce((n, c) => n + c.charCodeAt(0), 0) % 5;
  const avatar = (name, frame = "", big = false) =>
    `<span class="kk-avatar tone-${colorIdx(name)} ${big ? "big" : ""}" data-frame="${h(frame)}" aria-hidden="true">${h((name || "?").slice(0, 2).toUpperCase())}</span>`;
  const label = (row, sub = "") =>
    `<span class="kk-person">${avatar(row.name, row.frame)}<span class="kk-meta"><strong style="color:${hex(row.nick_color, "#f5f8ff")}">${h(row.name)}</strong><small style="color:${row.title ? hex(row.title_color) : "inherit"}">${h(row.title || sub)}</small></span></span>`;
  let section = "people",
    page = 0,
    req = 0,
    meToken = 0,
    timer,
    saving = false,
    viewData = null,
    search = "",
    pageCount = 1,
    legacyRows = null;
  let current = null,
    styleCache = new Map();
  panel.innerHTML = `
    <header class="kk-head">
      <div class="kk-emblem">${icon("shield")}</div>
      <div><small>ПУТЬ В КАДЕТЫ</small><h2 id="kkTitle">Панель администратора</h2></div>
      <button id="adminClose" class="kk-icon" title="Закрыть панель" aria-label="Закрыть панель">${icon("cross")}</button>
    </header>
    <div class="kk-tabs" role="group" aria-label="Разделы управления">
    ${Object.entries(tabs)
      .map(
        ([k, [i, t]]) =>
          `<button data-section="${k}">${icon(i)}${t} <span id="kkCount-${k}" hidden></span></button>`,
      )
      .join("")}
    </div>
    <div class="kk-body">
      <div class="kk-controls">
        <label class="kk-search">${icon("search")}<input id="kkSearch" type="search" maxlength="60" placeholder="Поиск по нику" aria-label="Поиск по нику" autocomplete="off"></label>
        <button id="adminRefresh" title="Обновить" aria-label="Обновить">${icon("refresh")}<span>Обновить</span></button>
      </div>
      <div id="kkBanner" hidden></div>
      <div id="adminStatus" role="status" hidden></div>
      <div id="adminList"></div>
      <footer class="kk-pager"><span id="kkRange"></span><button aria-label="Предыдущая страница" id="adminPrev" class="kk-icon">${icon("left")}</button>
      <span id="kkPage"></span><button aria-label="Следующая страница" id="adminNext" class="kk-icon">${icon("right")}</button></footer>
    </div>`;
  const dlg = document.createElement("dialog");
  dlg.className = "kk kk-dialog";
  dlg.setAttribute("aria-labelledby", "kkDlgTitle");
  document.body.append(dlg);
  open.innerHTML = icon("shield") + "Админ-панель";
  function notice(msg = "", bad = false) {
    $("adminStatus").textContent = msg;
    $("adminStatus").classList.toggle("bad", bad);
    $("adminStatus").hidden = !msg;
  }
  function close() {
    if (dlg.open) dlg.close();
    ++req;
    clearTimeout(timer);
    panel.hidden = true;
    open.setAttribute("aria-expanded", "false");
    $("adminList").replaceChildren();
    viewData = legacyRows = null;
    current = null;
    dlg.replaceChildren();
  }
  function reset() {
    close();
    meToken++;
    styleCache.clear();
    delete document.body.dataset.royalFrame;
    delete $("profileAvatar").dataset.frame;
    $("customTitle").textContent = "";
    $("customTitle").hidden = true;
    $("userName").style.color = "";
    $("myCoins").textContent = "";
    $("passGrant").hidden = true;
    $("xpProgress").value = 0;
    $("xpText").textContent = "";
    $("xpLevel").textContent = "Опыт";
    $("kkSearch").value = "";
    $("kkBanner").hidden = true;
    for (const k of ["people"]) $("kkCount-" + k).hidden = true;
  }
  async function profile() {
    const token = ++meToken,
      who = user;
    if (!who) return;
    $("profileAvatar").textContent = who.slice(0, 2).toUpperCase();
    try {
      const data = await rpc("ka35_me");
      if (!data || token !== meToken || user !== who) return;
      $("userName").style.color = hex(data.nick_color);
      $("customTitle").style.color = hex(data.title_color);
      $("customTitle").hidden = !data.title;
      $("customTitle").textContent = data.title || "";
      $("myCoins").innerHTML =
        icon("coin") + num(data.coins) + " <span>монет</span>";
      $("passGrant").hidden = !data.pass_to;
      $("passGrant").textContent =
        "Доступ Royal Pass до ступени " + data.pass_to;
      const xp = Number(data.xp);
      $("xpLevel").textContent = "Уровень " + (1 + Math.floor(xp / 200));
      $("xpText").textContent =
        num(xp) + " XP · " + (200 - (xp % 200)) + " до следующего уровня";
      $("xpProgress").value = xp % 200;
      document.body.dataset.royalFrame = data.frame || "";
      $("profileAvatar").dataset.frame = data.frame || "";
    } catch (e) {
      if (token === meToken) {
        $("myCoins").textContent = "";
        $("customTitle").hidden = true;
        if (who === user) loadXP();
      }
    }
  }
  async function styleRows(body) {
    if (!user) return;
    const nodes = [...body.querySelectorAll("[data-kk-name]")];
    if (!nodes.length) return;
    const target = user,
      names = nodes.map((td) => td.dataset.kkName.toLowerCase()),
      key = JSON.stringify(names);
    try {
      let cached = styleCache.get(key);
      if (!cached || Date.now() - cached.time > 30000) {
        const data = await rpc("ka35_styles", { p_names: names });
        if (user !== target) return;
        cached = { data, time: Date.now() };
        if (styleCache.size > 30) styleCache.clear();
        styleCache.set(key, cached);
      }
      nodes.forEach((td, i) => {
        const d = cached.data?.[names[i]];
        if (!d || !td.isConnected || !body.contains(td)) return;
        td.style.color = hex(d.nick_color);
        if (d.title) {
          const sub = document.createElement("small");
          sub.className = "kk-leader-title";
          sub.style.setProperty("color", hex(d.title_color), "important");
          sub.textContent = d.title;
          td.append(sub);
        }
      });
    } catch {
      /* В более ранней базе таблица доступна без оформления. */
    }
  }
  window.KA35 = {
    reset,
    close,
    profile,
    styleRows,
    get saving() {
      return saving;
    },
  };
  window.addEventListener("focus", () => {
    if (user && !$("accountBar").hidden && panel.hidden && !saving) profile();
  });
  function alignPanel() {
    if (panel.hidden || $("accountBar").hidden) return;
    const nav = document.querySelector(".platform-nav");
    const offset = (nav?.getBoundingClientRect().height || 0) + 12;
    window.scrollTo({
      top: Math.max(
        0,
        window.scrollY + panel.getBoundingClientRect().top - offset,
      ),
      behavior: "instant",
    });
  }
  function switchTo(tab) {
    if (!adminAllowed || saving) return;
    section = tab;
    page = 0;
    search = "";
    $("kkSearch").value = "";
    legacyRows = null;
    $("kkSearch").placeholder =
      section === "history"
        ? "Поиск по нику"
        : section === "legacy"
          ? "Ник на этой странице"
          : "Поиск по нику";
    $("kkSearch").setAttribute("aria-label", $("kkSearch").placeholder);
    panel
      .querySelectorAll("[data-section]")
      .forEach((el) =>
        el.setAttribute("aria-pressed", String(el.dataset.section === section)),
      );
    return load();
  }
  open.onclick = () => {
    if (!adminAllowed || saving) return;
    if (!panel.hidden) {
      close();
      return;
    }
    panel.hidden = false;
    open.setAttribute("aria-expanded", "true");
    switchTo("people").then(alignPanel);
    alignPanel();
  };
  $("adminClose").onclick = () => {
    close();
    open.focus();
  };
  panel
    .querySelectorAll("[data-section]")
    .forEach((b) => (b.onclick = () => switchTo(b.dataset.section)));
  $("kkSearch").oninput = (e) => {
    search = e.target.value.trim();
    clearTimeout(timer);
    ++req;
    if (section === "legacy" && legacyRows) {
      renderLegacy(legacyRows);
      return;
    }
    if (section !== "legacy") page = 0;
    timer = setTimeout(() => load(), 210);
  };
  $("adminRefresh").onclick = () => load();
  $("adminPrev").onclick = () => {
    if (page > 0) {
      page--;
      load().then(alignPanel);
    }
  };
  $("adminNext").onclick = () => {
    if (page + 1 < pageCount) {
      page++;
      load().then(alignPanel);
    }
  };
  function formatValue(k, val) {
    if (val == null) return "—";
    if (k === "frame") return frames[val] || "—";
    if (k === "skill") return skills[val] || "—";
    if (k === "pass_to") return val ? "До " + val : "По XP";
    if (typeof val === "boolean") return val ? "Вкл." : "Выкл.";
    if (typeof val === "number") return num(val);
    return String(val) || "—";
  }
  function roundText(r) {
    return `${branchLabels[r.branch]} · ${modeLabels[r.mode]} · ${r.score} ${r.branch === "flags" ? "из 20" : "баллов"} · ${fmt(r.seconds)} · ошибок ${r.errors}${r.best ? " · рекорд" : ""}`;
  }
  function diffHTML(changes) {
    return Object.entries(changes)
      .filter(([k, a]) => k === "round" || a[0] !== a[1])
      .map(([k, pair]) => {
        if (k === "round") return `<span>${h(roundText(pair))}</span>`;
        return `<span>${h(names[k] || k)} <s>${h(formatValue(k, pair[0]))}</s> → <b>${h(formatValue(k, pair[1]))}</b></span>`;
      })
      .join("");
  }
  const rowAction = (act, i, text, ic = "pencil", extra = "") =>
    `<button data-act="${act}" data-i="${i}" class="${extra}">${icon(ic)}${text}</button>`;
  const empty = () =>
    `<div class="kk-empty">${icon(search ? "search" : "book")}<b>${search ? "Совпадений нет" : section === "history" ? "Журнал пока пуст" : "Здесь пока нет участников"}</b><span>${search ? "Проверь ник или очисти поиск." : section === "history" ? "Здесь появятся подтверждённые действия администраторов." : ""}</span></div>`;
  function rowsHTML(rows) {
    if (!rows.length) return empty();
    if (section === "people") {
      return (
        `<div class="kk-table-head kk-person-grid"><span>Игрок</span><span>Монеты</span><span>Опыт</span><span></span></div>` +
        rows
          .map(
            (r, i) => `<div class="kk-row kk-person-grid">
      ${label(r, r.name === user ? "Твой аккаунт" : "Уровень " + (1 + Math.floor(r.xp / 200)))}
      <span class="kk-stat coin">${icon("coin")}${num(r.coins)}</span>
      <span class="kk-stat xp">${num(r.xp)} <small>XP</small></span>
      ${rowAction("reward", i, "Наградить", "gift", "kk-gift")}
      </div>`,
          )
          .join("")
      );
    }
    return rows
      .map(
        (
          r,
        ) => `<article class="kk-log"><div class="kk-log-head"><strong>${h(actions[r.action])} · ${h(r.target_name)}</strong><time>${h(date(r.at_time))}</time></div>
      <div class="kk-diff">${diffHTML(r.changes)}</div><p>${h(r.actor_name)}${r.note ? " · " + h(r.note) : ""}</p></article>`,
      )
      .join("");
  }
  function renderLegacy(rows) {
    const visible = rows
      .map((r, i) => ({ ...r, i }))
      .filter((r) => r.name.toLowerCase().includes(search.toLowerCase()));
    const record = (a, t) => (a == null ? "—" : num(a) + " / " + fmt(t));
    $("adminList").innerHTML =
      visible
        .map(
          (
            r,
          ) => `<div class="kk-row kk-legacy"><div>${label(r, r.admin ? "Администратор" : r.blocked ? "Заблокирован" : "Игрок")}<small>Лёгкий · ${h(record(r.score, r.seconds))}　 Сложный · ${h(record(r.hard_score, r.hard_seconds))}</small></div>
</div>`,
        )
        .join("") || empty();
  }
  async function load(success = "") {
    if (!adminAllowed || panel.hidden) return;
    clearTimeout(timer);
    const token = ++req;
    notice(success);
    const root = $("adminList");
    viewData = null;
    root.setAttribute("aria-busy", "true");
    root.innerHTML = '<div class="kk-loading">Загрузка…</div>';
    $("kkBanner").hidden = true;
    $("adminPrev").disabled =
      $("adminNext").disabled =
        true;
    $("kkRange").textContent = $("kkPage").textContent = "";
    try {
      if (section === "legacy") {
        const rows = await api("adminPlayers", { offset: page * 100 });
        if (token !== req) return;
        if (!Array.isArray(rows))
          throw Error("Не удалось получить список модерации.");
        if (!rows.length && page > 0) {
          page--;
          return load();
        }
        legacyRows = rows;
        renderLegacy(rows);
        notice("Просмотр статусов и рекордов. Изменение аккаунтов в этой версии базы недоступно.");
        pageCount = page + 1 + Number(rows.length === 100);
        $("kkRange").textContent = "На странице " + rows.length;
      } else {
        const data = await rpc("ka35_read", {
          p_view: section,
          p_search: search,
          p_page: page,
        });
        if (token !== req) return;
        if (!Array.isArray(data?.items))
          throw Error("Не удалось загрузить список.");
        pageCount = Math.max(1, Math.ceil(data.total / data.size));
        if (page >= pageCount) {
          page = pageCount - 1;
          return load(success);
        }
        viewData = data;
        for (const k of ["people"]) {
          $("kkCount-" + k).hidden = false;
          $("kkCount-" + k).textContent = num(data[k]);
        }
        $("kkRange").textContent = data.total
          ? `${page * data.size + 1}–${page * data.size + data.items.length} из ${num(data.total)}`
          : "Всего 0";
        root.innerHTML = rowsHTML(data.items);
      }
      $("kkPage").textContent =
        section === "legacy" ? String(page + 1) : `${page + 1} / ${pageCount}`;
      $("adminPrev").disabled = page === 0;
      $("adminNext").disabled = page + 1 >= pageCount;
    } catch (e) {
      if (token === req) {
        root.replaceChildren();
        notice((success ? success + " " : "") + err(e), true);
      }
    } finally {
      if (token === req) root.setAttribute("aria-busy", "false");
    }
  }

  const options = (obj, sel) =>
    Object.entries(obj)
      .map(
        ([v, n]) =>
          `<option value="${h(v)}" ${String(sel) === v ? "selected" : ""}>${h(n)}</option>`,
      )
      .join("");
  function startForm(title, markup, review, cta = "Проверить", flag = "gift") {
    current = null;
    dlg.innerHTML = `<form id="kkForm">
      <header class="kk-dlg-header"><span>${icon(flag)}</span><h2 id="kkDlgTitle">${h(title)}</h2>
      <button type="button" class="kk-icon" id="kkCancel" aria-label="Закрыть окно">${icon("cross")}</button></header>
      <div class="kk-content">
        <div id="kkEdit">${markup}</div>
        <div id="kkCheck" hidden></div>
        <p id="kkError" role="alert" hidden></p>
      </div>
      <footer class="kk-dlg-footer">
        <button type="button" id="kkBack">Отмена</button>
        <button type="submit" id="kkSend" class="kk-gold">${h(cta)}${icon("right")}</button>
      </footer></form>`;
    $("kkCancel").onclick = () => dlg.close();
    $("kkBack").onclick = () => {
      if (!current) {
        dlg.close();
        return;
      }
      if (current.noBack) {
        dlg.close();
        return;
      }
      current = null;
      $("kkForm").noValidate = false;
      $("kkEdit").hidden = false;
      $("kkCheck").hidden = true;
      $("kkError").hidden = true;
      $("kkBack").textContent = "Отмена";
      $("kkSend").className = "kk-gold";
      $("kkSend").innerHTML = h(cta) + icon("right");
      $("kkSend").disabled = false;
    };
    $("kkForm").onsubmit = (ev) => {
      ev.preventDefault();
      if (saving) return;
      if (current) return submit();
      $("kkError").hidden = true;
      try {
        review();
      } catch (e) {
        dialogError(err(e));
      }
    };
    if (!dlg.open) dlg.showModal();
    dlg.querySelector(".kk-content").scrollTop = 0;
  }
  function dialogError(msg) {
    $("kkError").textContent = msg;
    $("kkError").hidden = false;
    $("kkError").scrollIntoView({ block: "nearest" });
  }
  function check(
    action,
    target,
    data,
    heading,
    detail,
    danger = false,
    noBack = false,
  ) {
    const same =
      dlg.dataset.signature === JSON.stringify([action, target, data]);
    if (!same) {
      dlg.dataset.signature = JSON.stringify([action, target, data]);
      dlg.dataset.key = uuid();
    }
    current = { action, target, data, key: dlg.dataset.key, noBack };
    $("kkForm").noValidate = true;
    $("kkError").hidden = true;
    $("kkEdit").hidden = true;
    $("kkCheck").hidden = false;
    $("kkCheck").innerHTML =
      `<p class="kk-kicker">ПОДТВЕРЖДЕНИЕ</p><h3>${h(heading)}</h3>${detail}${data.note ? `<p>Комментарий · ${h(data.note)}</p>` : ""}`;
    $("kkBack").textContent = noBack ? "Отмена" : "Изменить";
    $("kkSend").innerHTML =
      icon("tick") + (danger ? "Подтвердить действие" : "Подтвердить");
    $("kkSend").className = danger ? "kk-danger" : "kk-gold";
    $("kkSend").disabled = true;
    const c = current;
    setTimeout(() => {
      if (c === current && dlg.open && !saving) $("kkSend").disabled = false;
    }, 290);
    dlg.querySelector(".kk-content").scrollTop = 0;
    $("kkBack").focus();
  }
  dlg.addEventListener("cancel", (e) => {
    if (saving) e.preventDefault();
  });
  dlg.addEventListener("close", () => {
    current = null;
    delete dlg.dataset.key;
    delete dlg.dataset.signature;
  });
  async function submit() {
    if (!current || saving || !adminAllowed || $("kkSend").disabled) return;
    saving = true;
    const c = current,
      who = user,
      a = adminEpoch;
    const controls = [...dlg.querySelectorAll("button:not(:disabled)")];
    controls.forEach((b) => (b.disabled = true));
    $("kkSend").textContent = "Сохранение…";
    $("kkError").hidden = true;
    try {
      const answer = await rpc("ka35_change", {
        p_request: c.key,
        p_action: c.action,
        p_target: c.target,
        p_data: c.data,
      });
      if (!answer?.ok) throw Error("Сервер не подтвердил действие.");
      if (a !== adminEpoch || who !== user) return;
      const result =
        `Профиль ${c.data.expected.name} обновлён.`;
      dlg.close();
      styleCache.clear();
      if (c.data.expected.name === user) profile();
      showRecord();
      await load(result);
    } catch (e) {
      if (a !== adminEpoch || who !== user || !dlg.open) return;
      dialogError(err(e));
      controls.forEach((b) => (b.disabled = false));
      $("kkSend").textContent = "Повторить";
    } finally {
      saving = false;
    }
  }
  function amount(id, caption, bal) {
    return `<div class="kk-amount">
    <div><label for="${id}">${caption}</label><span>Есть ${num(bal)}</span></div>
    <div class="kk-math"><select id="${id}Sign" aria-label="Операция · ${caption}"><option value="1">+ Начислить</option><option value="-1">− Списать</option></select>
    <input id="${id}" type="number" step="1" min="0" max="9999999999" placeholder="0" inputmode="numeric"></div>
    </div>`;
  }
  function showReward(r) {
    const preview =
      () => `<div class="kk-preview"><div id="kkAvatar"></div><div class="kk-preview-info">
       <strong id="kkNick">${h(r.name)}</strong><span id="kkTitleSample"></span>
       <div class="kk-bal"><span class="coin">${icon("coin")}<b id="kkCoinTotal"></b></span><span class="xp"><b id="kkXPTotal"></b> XP</span><span id="kkLvl"></span></div>
    </div></div>`;
    const fieldValue = (id) =>
      Number($(id).value || 0) * Number($(id + "Sign").value);
    const data = () => ({
      expected: r,
      coins: fieldValue("kkCoins"),
      xp: fieldValue("kkXp"),
      title: $("kkHonor").value.trim(),
      frame: $("kkFrame").value,
      nick_color: $("kkNameColor").value,
      title_color: $("kkTitleColor").value,
      pass_to: Number($("kkPass").value),
      note: $("kkNote").value.trim(),
    });
    const details = () => {
      const d = data();
      return { ...d, coins: r.coins + d.coins, xp: r.xp + d.xp };
    };
    const paint = () => {
      const v = details();
      $("kkAvatar").innerHTML = avatar(r.name, v.frame, true);
      $("kkNick").style.color = hex(v.nick_color);
      $("kkTitleSample").textContent = v.title || "Без титула";
      $("kkTitleSample").style.color = v.title ? hex(v.title_color) : "";
      $("kkCoinTotal").textContent = num(v.coins);
      $("kkXPTotal").textContent = num(v.xp);
      $("kkLvl").textContent =
        v.xp < 0 ? "" : "Ур. " + (Math.floor(v.xp / 200) + 1);
      const bad =
        v.xp < 0 || v.xp > 9999999999 || v.coins < 0 || v.coins > 2000000000;
      $("kkLimit").hidden = !bad;
      if (!current) $("kkSend").disabled = bad;
      $("kkPassLabel").textContent =
        "С учётом XP будет открыто " +
        Math.min(50, Math.max(v.pass_to, Math.floor(v.xp / 200))) +
        " из 50 ступеней.";
    };
    const review = () => {
      const d = data(),
        v = details();
      const changes = {};
      for (const k of [
        "coins",
        "xp",
        "title",
        "nick_color",
        "title_color",
        "frame",
        "pass_to",
      ])
        if (v[k] !== r[k]) changes[k] = [r[k], v[k]];
      if (!Object.keys(changes).length)
        throw Error("Укажите сумму или измените оформление.");
      check(
        "reward",
        r.uid,
        d,
        `Изменить профиль ${r.name}?`,
        `<div class="kk-diff kk-compare">${diffHTML(changes)}</div>
          <p>${d.frame && d.frame !== r.frame ? "Рамка перейдёт в коллекцию и сразу появится в профиле. " : ""}Изменения попадут в журнал.</p>`,
      );
    };
    startForm(
      "Награды игрока",
      `${preview()}
      <div class="kk-pair">${amount("kkCoins", "Монеты", r.coins)}${amount("kkXp", "Опыт XP", r.xp)}</div>
      <p class="kk-warning" id="kkLimit" hidden>Недопустимый баланс. Монеты от 0 до 2 000 000 000, опыт до 9 999 999 999.</p>
      <div class="kk-line">
        <label>Титул<input type="text" id="kkHonor" maxlength="60" placeholder="Свой титул" value="${h(r.title)}" autocomplete="off"></label>
        <label>Цвет ника<input id="kkNameColor" type="color" value="${hex(r.nick_color)}"></label>
        <label>Цвет титула<input id="kkTitleColor" type="color" value="${hex(r.title_color)}"></label>
      </div>
      <div class="kk-pair">
        <label>Рамка профиля<select id="kkFrame">${options(frames, r.frame)}</select></label>
        <label>Доступ Royal Pass<select id="kkPass">${options(
          Array.from({ length: 51 }, (_, i) =>
            i ? "До ступени " + i : "Только по XP",
          ),
          r.pass_to,
        )}</select></label>
      </div>
      <p class="kk-hint" id="kkPassLabel"></p>
      <label>Комментарий для журнала<input id="kkNote" type="text" maxlength="160" placeholder="Необязательно" autocomplete="off"></label>
    `,
      review,
    );
    dlg.querySelectorAll("[data-gift]").forEach(b=>b.onclick=()=>{
      const k=b.dataset.gift;
      if(k==="title")$("kkHonor").value="Знаток погон";
      else {$("kk"+k+"Sign").value="1";$("kk"+k).value=k==="Coins"?50:200}
      paint();
    });
    $("kkForm").addEventListener("input", paint);
    paint();
  }
  $("adminList").onclick = (e) => {
    const b = e.target.closest("button[data-act]");
    if (!b || !adminAllowed || saving) return;
    const i = +b.dataset.i,
      act = b.dataset.act;
    if (act === "reward") showReward(viewData.items[i]);
  };
})();
