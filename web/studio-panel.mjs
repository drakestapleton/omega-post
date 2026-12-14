// Omega Studio (omega-verdant) embeddable Web Component: <omega-post-panel api-base="">
// Zero external dependencies, zero trackers, AienOS tokens compatible.

export class OmegaPostPanel extends HTMLElement {
  connectedCallback() {
    const base = this.getAttribute("api-base") || "";
    this.innerHTML = "";
    const wrap = document.createElement("div");
    wrap.className = "op-studio-panel";
    const head = document.createElement("div");
    head.textContent = "Omega Post — Sovereign Planes (OMCG01 Locked)";
    const status = document.createElement("pre");
    status.textContent = "Loading...";
    wrap.append(head, status);
    this.appendChild(wrap);
    Promise.all([
      fetch(`${base}/api/post/decisions`).then((r) => r.json()),
      fetch(`${base}/api/post/salon`).then((r) => r.json()),
      fetch(`${base}/api/post/utility`).then((r) => r.json()),
      fetch(`${base}/api/post/caps`).then((r) => r.json()),
    ])
      .then(([d, s, u, c]) => {
        status.textContent = JSON.stringify(
          { decisions: d.length, salon: s.length, utility: u.length, active_caps: c.filter((x) => !x.revoked).length },
          null,
          2,
        );
      })
      .catch((err) => {
        status.textContent = `Unavailable: ${err.message}`;
      });
  }
}

if (typeof customElements !== "undefined" && !customElements.get("omega-post-panel")) {
  customElements.define("omega-post-panel", OmegaPostPanel);
}
