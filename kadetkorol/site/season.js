(() => {
  const root = document.createElement("section");
  root.id = "royalSeason";
  root.className = "platform-page";
  root.hidden = true;
  root.innerHTML = `<p class="hero-kicker">ROYAL SEASON · I</p><h1>Восхождение короля</h1><p>Твой опыт, ежедневные награды и коллекция оформления.</p><div class="royal-grid"><article><small>УРОВЕНЬ</small><h2 id="royalLevel">—</h2><progress id="royalProgress" max="200" value="0"></progress><p id="royalXP"></p></article><article><small>МОНЕТЫ</small><h2 id="royalCoins">—</h2><button id="royalDaily">Получить ежедневную награду</button></article></div><section class="pass-panel"><p class="hero-kicker">ROYAL PASS · СЕЗОН I</p><h2>Путь к короне</h2><p id="passSummary">50 уровней · 200 XP за ступень</p><div class="pass-controls"><button id="passPrev">← Назад</button><button id="passCurrent">Мой уровень</button><button id="passNext">Вперёд →</button></div><div id="passTrack" class="pass-track" tabindex="0" aria-label="Цепочка наград"></div></section><h2>Королевская коллекция</h2><div id="royalShop" class="royal-grid"></div><p id="royalStatus" role="status"></p><h2>Достижения</h2><div id="royalAwards" class="royal-grid"></div>`;
  document.querySelector("main").append(root);
  const nav = document.createElement("button");
  nav.textContent = "Сезон";
  document.querySelector(".platform-links").append(nav);
  const items = [
    ["gold", "Золотая рамка", 100],
    ["ice", "Ледяная рамка", 150],
    ["violet", "Аметистовая рамка", 250],
    ["royal", "Королевская рамка", 0],
    ["aurora", "Северное сияние", null],
    ["eclipse", "Затмение", null],
  ];
  let epoch = 0;
  function status(s) {
    $("royalStatus").textContent = s;
  }
  async function refresh() {
    const e = ++epoch,
      who = user;
    try {
      const [base,extra] = await Promise.all([flagRPC("ka_royal_state"),flagRPC("ka35_me").catch(()=>null)]);
      const d = {...base,...extra,owned:base.owned||[]};
      if (e !== epoch || who !== user) return;
      const xp = Number(d.xp);
      renderPass(xp, e, who, Number(d.pass_to || 0));
      const level = 1 + Math.floor(xp / 200);
      $("royalLevel").textContent =
        level +
        " · " +
        (level >= 25
          ? "Король"
          : level >= 15
            ? "Легенда"
            : level >= 8
              ? "Рыцарь"
              : "Кадет");
      $("royalProgress").value = xp % 200;
      $("royalXP").textContent = xp + " XP";
      $("royalCoins").textContent = d.coins;
      $("royalDaily").disabled = d.claimed;
      const shop = $("royalShop");
      const equipped = d.frame ?? d.equipped;
      shop.replaceChildren();
      for (const [id, name, cost] of items) {
        if (cost === null && !d.owned.includes(id)) continue;
        const a = document.createElement("article"),
          h = document.createElement("h3"),
          b = document.createElement("button");
        h.textContent = name;
        a.className = "royal-" + id;
        b.textContent = d.owned.includes(id)
          ? equipped === id
            ? "Выбрано"
            : "Выбрать"
          : cost + " монет";
        b.disabled =
          equipped === id || (id === "royal" && !d.owned.includes(id));
        if (id === "royal" && !d.owned.includes(id))
          b.textContent = "Награда 50-го уровня";
        b.onclick = () => act("ka_royal_item", { p_item: id });
        a.append(h, b);
        shop.append(a);
      }
      document.body.dataset.royalFrame = equipped || "";
      const awards = $("royalAwards");
      awards.replaceChildren();
      for (const [n, t] of [
        [200, "Первый уровень"],
        [1000, "Опытный игрок"],
        [5000, "Королевская легенда"],
      ]) {
        const a = document.createElement("article");
        a.textContent = (xp >= n ? "◆ " : "◇ ") + t + " · " + n + " XP";
        awards.append(a);
      }
    } catch (err) {
      status(
        "Сезон недоступен: " + err.message + ". Выполни royal_season.sql.",
      );
    }
  }
  async function act(fn, args = {}) {
    try {
      status("Сохраняем…");
      await flagRPC(fn, args);
      status("Готово!");
      await refresh();
    } catch (e) {
      status(e.message);
    }
  }
  let passBusy = false;
  async function renderPass(xp, e, who, grant) {
    const track = $("passTrack");
    const offset = track.scrollLeft;
    try {
      const claimed = await flagRPC("ka_pass_state");
      if (e !== epoch || who !== user) return;
      track.replaceChildren();
      const unlocked = Math.min(50, Math.max(grant, Math.floor(xp / 200)));
      $("passSummary").textContent =
        `${unlocked} / 50 ступеней открыто · ${xp} XP · ${claimed.length} наград получено` +
        (grant > 0 ? " · Администратор открыл ступени до " + grant : "");
      for (let n = 1; n <= 50; n++) {
        const special = {
          10: "Ледяная рамка",
          20: "Аметистовая рамка",
          30: "Золотая рамка",
          50: "Королевская рамка",
        }[n];
        const done = claimed.includes(n),
          ready = n <= unlocked;
        const a = document.createElement("article");
        a.className =
          "pass-step " +
          (done ? "claimed" : ready ? "ready" : "locked") +
          (n % 10 === 0 ? " milestone" : "");
        a.dataset.level = n;
        const coins = n % 10 === 0 ? 500 : 50 + n * 10;
        a.innerHTML = `<div class="pass-node">${n}</div><div class="pass-reward"><div class="pass-symbol">${special ? "♛" : "◉"}</div><strong>${coins} монет</strong>${special ? "<small>" + special + "</small>" : ""}<small>${n * 200} XP</small><button ${done || !ready ? "disabled" : ""}>${done ? "✓ Получено" : ready ? "Забрать" : "🔒 Закрыто"}</button></div>`;
        a.querySelector("button").onclick = async () => {
          if (passBusy) return;
          passBusy = true;
          a.querySelector("button").disabled = true;
          try {
            await flagRPC("ka_pass_claim", { p_level: n });
            status("Награда получена!");
            await refresh();
          } catch (err) {
            status(err.message);
            a.querySelector("button").disabled = false;
          } finally {
            passBusy = false;
          }
        };
        track.append(a);
      }
      track.scrollLeft = offset;
      $("passCurrent").onclick = () =>
        track
          .querySelector(`[data-level="${Math.min(50, unlocked + 1)}"]`)
          ?.scrollIntoView({
            behavior: "smooth",
            block: "nearest",
            inline: "center",
          });
    } catch (err) {
      track.textContent = "Для пропуска выполни royal_pass.sql: " + err.message;
    }
  }
  $("passPrev").onclick = () =>
    $("passTrack").scrollBy({ left: -420, behavior: "smooth" });
  $("passNext").onclick = () =>
    $("passTrack").scrollBy({ left: 420, behavior: "smooth" });
  $("royalDaily").onclick = () => act("ka_royal_daily");
  const old = platformNavigate;
  platformNavigate = function (page) {
    root.hidden = true;
    nav.classList.remove("nav-active");
    return old(page);
  };
  nav.onclick = () => {
    if (!user || busy || playing || battleRunning || window.KA35?.saving)
      return;
    status("");
    flagReset();
    old("home");
    $("platformHome").hidden = true;
    root.hidden = false;
    nav.classList.add("nav-active");
    $("navHome").classList.remove("nav-active");
    refresh();
  };
  $("logout").addEventListener("click", () => {
    root.hidden = true;
    epoch++;
    $("passTrack").replaceChildren();
    $("royalCoins").textContent = "—";
    $("royalXP").textContent = "";
    $("royalLevel").textContent = "—";
    $("royalStatus").textContent = "";
    $("passSummary").textContent = "";
    $("royalShop").replaceChildren();
    $("royalAwards").replaceChildren();
    $("royalProgress").value = 0;
    delete document.body.dataset.royalFrame;
  });
})();
