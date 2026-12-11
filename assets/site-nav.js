// Shared header and top navigation tweaks that need to reach inside GCDS shadow roots.
(() => {
  const sheet = css => {
    const s = new CSSStyleSheet();
    s.replaceSync(css);
    return s;
  };
  // GCDS underlines top-nav links by default; show the underline on hover only.
  const topNavLinkSheet = sheet('.gcds-nav-link--topnav:not(:hover) { text-decoration-line: none; }');
  // Make the brand row (signature + language toggle) full width to match the top nav.
  const headerSheet = sheet('.brand__container { max-width: none; width: calc(100% - 3rem); }');

  const adopt = async (el, styles) => {
    await customElements.whenDefined(el.localName);
    await el.componentOnReady?.();
    const root = el.shadowRoot;
    if (root && !root.adoptedStyleSheets.includes(styles)) root.adoptedStyleSheets = [...root.adoptedStyleSheets, styles];
  };

  document.querySelectorAll('gcds-top-nav gcds-nav-link').forEach(el => adopt(el, topNavLinkSheet));

  const header = document.querySelector('gcds-header');
  if (header) {
    adopt(header, headerSheet);
    // Pages size their layout below the header with --header-height.
    new ResizeObserver(() => {
      document.documentElement.style.setProperty('--header-height', `${header.offsetHeight}px`);
    }).observe(header);
  }
})();
