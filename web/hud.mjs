// Omega Post Local HUD client — zero external fetches, zero trackers.

const AUTH_LABELS = ["UNVERIFIED", "AUTH_PASS", "AUTH_PARTIAL", "AUTH_FAIL"];
const PLANE_LABELS = ["UTILITY", "DECISION", "SALON", "EMERGENCY"];
const AUTONOMY_LABELS = ["SILENT_LOG", "DRAFT_ONLY", "DROID_NEGOTIATE", "HUMAN_ONLY"];

function el(tag, cls, text) {
  const n = document.createElement(tag);
  if (cls) n.className = cls;
  if (text !== undefined) n.textContent = text;
  return n;
}

function toast(msg) {
  const t = document.getElementById("op-toast");
  if (!t) return;
  t.textContent = msg;
  t.hidden = false;
  clearTimeout(window.__opToastTimer);
  window.__opToastTimer = setTimeout(() => { t.hidden = true; }, 3500);
}

async function apiGet(path) {
  const r = await fetch(path, { credentials: "same-origin" });
  if (!r.ok) throw new Error(`HTTP ${r.status}`);
  return r.json();
}

async function apiPost(path, body) {
  const r = await fetch(path, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  const data = await r.json();
  return { ok: r.ok, status: r.status, data };
}

function renderCardList(targetId, items, isDecision) {
  const root = document.getElementById(targetId);
  root.replaceChildren();
  if (!items.length) {
    root.appendChild(el("div", "op-card op-meta", "No items in this plane."));
    return;
  }
  for (const item of items) {
    const card = el("article", "op-card");
    const top = el("div", "op-card-top");
    top.appendChild(el("h3", "op-card-title", item.subject || "(no subject)"));
    top.appendChild(el("span", "op-meta", item.from || "unknown"));
    card.appendChild(top);

    const badges = el("div", "op-badges");
    const authLbl = AUTH_LABELS[item.auth] || "UNVERIFIED";
    const authCls = item.auth === 1 ? "op-badge op-badge-ok" : item.auth === 3 ? "op-badge op-badge-danger" : "op-badge op-badge-warn";
    badges.appendChild(el("span", authCls, authLbl));
    if (item.trackers_stripped > 0) {
      badges.appendChild(el("span", "op-badge op-badge-info", `TRACKERS_STRIPPED:${item.trackers_stripped}`));
    }
    if (item.injection_blocked) {
      badges.appendChild(el("span", "op-badge op-badge-danger", "INJECTION_QUARANTINED"));
    }
    badges.appendChild(el("span", "op-badge", `SHA256:${(item.capsule_sha256 || "").slice(0, 12)}`));
    card.appendChild(badges);

    card.appendChild(el("p", "", item.summary || ""));

    if (isDecision) {
      const actions = el("div", "op-actions");
      const shaIn = el("input", "op-input");
      shaIn.placeholder = "Paste exact draft SHA-256 to authorize send";
      shaIn.value = item.draft_sha256 || "";
      const btnApp = el("button", "op-btn op-btn-sm", "Approve & Send");
      btnApp.type = "button";
      btnApp.addEventListener("click", async () => {
        const res = await apiPost("/api/post/approve", {
          id: item.id,
          expected_sha256: shaIn.value.trim(),
          action: "approve",
        });
        toast(res.ok ? `Approved ${item.id} (OMCG01 verified)` : `Blocked (${res.status}): ${res.data.error}`);
      });
      const btnRej = el("button", "op-btn op-btn-danger op-btn-sm", "Reject");
      btnRej.type = "button";
      btnRej.addEventListener("click", async () => {
        const res = await apiPost("/api/post/approve", {
          id: item.id,
          expected_sha256: shaIn.value.trim(),
          action: "reject",
        });
        toast(res.ok ? `Rejected ${item.id}` : `Refused (${res.status}): ${res.data.error}`);
      });
      actions.append(shaIn, btnApp, btnRej);
      card.appendChild(actions);
    }
    root.appendChild(card);
  }
}

function renderUtility(items) {
  const tbody = document.getElementById("list-utility");
  tbody.replaceChildren();
  if (!items.length) {
    const tr = el("tr");
    const td = el("td", "op-meta", "No utility ledger entries yet.");
    td.colSpan = 4;
    tr.appendChild(td);
    tbody.appendChild(tr);
    return;
  }
  for (const item of items) {
    const tr = el("tr");
    tr.appendChild(el("td", "op-mono", item.from || ""));
    tr.appendChild(el("td", "", item.subject || ""));
    tr.appendChild(el("td", "op-mono", String(item.trackers_stripped || 0)));
    tr.appendChild(el("td", "op-mono", (item.capsule_sha256 || "").slice(0, 16)));
    tbody.appendChild(tr);
  }
}

function renderCaps(caps) {
  const tbody = document.getElementById("list-caps");
  tbody.replaceChildren();
  for (const cap of caps) {
    const tr = el("tr");
    tr.appendChild(el("td", "op-mono", cap.cap_id));
    tr.appendChild(el("td", "", cap.label));
    tr.appendChild(el("td", "op-mono", PLANE_LABELS[cap.max_plane] || String(cap.max_plane)));
    tr.appendChild(el("td", "op-mono", AUTONOMY_LABELS[cap.autonomy_mode] || String(cap.autonomy_mode)));
    tr.appendChild(el("td", "op-mono", String(cap.rate_limit)));
    const st = el("td");
    st.appendChild(el("span", cap.revoked ? "op-badge op-badge-danger" : "op-badge op-badge-ok", cap.revoked ? "REVOKED" : "ACTIVE"));
    tr.appendChild(st);
    const act = el("td");
    if (!cap.revoked) {
      const btn = el("button", "op-btn op-btn-danger op-btn-sm", "Revoke");
      btn.type = "button";
      btn.addEventListener("click", async () => {
        const res = await apiPost("/api/post/cap/revoke", { cap_id: cap.cap_id });
        toast(res.ok ? `Revoked ${cap.label}` : `Revoke failed (${res.status})`);
        await refreshAll();
      });
      act.appendChild(btn);
    } else {
      act.appendChild(el("span", "op-meta", "Revoked"));
    }
    tr.appendChild(act);
    tbody.appendChild(tr);
  }
}

async function refreshAll() {
  const [decisions, salon, utility, caps, quarantine] = await Promise.all([
    apiGet("/api/post/decisions"),
    apiGet("/api/post/salon"),
    apiGet("/api/post/utility"),
    apiGet("/api/post/caps"),
    apiGet("/api/post/quarantine"),
  ]);
  document.getElementById("cnt-decisions").textContent = String(decisions.length);
  document.getElementById("cnt-salon").textContent = String(salon.length);
  document.getElementById("cnt-utility").textContent = String(utility.length);
  document.getElementById("cnt-caps").textContent = String(caps.length);
  document.getElementById("cnt-quarantine").textContent = String(quarantine.length);
  renderCardList("list-decisions", decisions, true);
  renderCardList("list-salon", salon, false);
  renderUtility(utility);
  renderCaps(caps);
  renderCardList("list-quarantine", quarantine, false);
}

for (const btn of document.querySelectorAll("[data-tab]")) {
  btn.addEventListener("click", () => {
    const tab = btn.dataset.tab;
    for (const b of document.querySelectorAll("[data-tab]")) {
      const active = b.dataset.tab === tab;
      b.classList.toggle("is-active", active);
      b.setAttribute("aria-selected", String(active));
    }
    for (const p of document.querySelectorAll(".op-panel")) {
      p.hidden = p.id !== `panel-${tab}`;
    }
  });
}

for (const btn of document.querySelectorAll("[data-theme-btn]")) {
  btn.addEventListener("click", () => {
    const theme = btn.dataset.themeBtn;
    document.documentElement.setAttribute("data-theme", theme);
    for (const b of document.querySelectorAll("[data-theme-btn]")) {
      b.setAttribute("aria-pressed", String(b.dataset.themeBtn === theme));
    }
  });
}

for (const btn of document.querySelectorAll("[data-preset]")) {
  btn.addEventListener("click", async () => {
    const label = document.getElementById("mint-label").value.trim() || "scoped-cap";
    const preset = btn.dataset.preset;
    const res = await apiPost("/api/post/cap/mint", { label, preset });
    if (res.ok) {
      document.getElementById("mint-result").textContent = `Minted ${res.data.label}: ${res.data.cap_id}`;
      toast(`Minted capability ${res.data.cap_id.slice(0, 12)}`);
      await refreshAll();
    } else {
      toast(`Mint refused (${res.status})`);
    }
  });
}

document.getElementById("btn-refresh").addEventListener("click", () => {
  refreshAll().then(() => toast("Refreshed")).catch((e) => toast(e.message));
});

refreshAll().catch((e) => toast(`HUD load error: ${e.message}`));
