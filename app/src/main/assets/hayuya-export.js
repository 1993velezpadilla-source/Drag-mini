(() => {
  "use strict";
  // Page-local export UI helper. No request hooks, private resources, or token access.
  function visible(e) {
    const style = getComputedStyle(e);
    return e.getClientRects().length > 0 && !e.disabled &&
      e.getAttribute("aria-disabled") !== "true" &&
      style.visibility !== "hidden" && style.display !== "none";
  }
  function exportsOnPage() {
    return Array.from(document.querySelectorAll('button,[role="button"],a'))
      .filter(e => visible(e) && /^export(\s|$)/i.test((e.innerText || e.getAttribute("aria-label") || "").trim()));
  }
  return {
    inspect() { return {ready: document.readyState, canvas: document.querySelectorAll("canvas").length, exportControls: exportsOnPage().length}; },
    openExport() {
      const options = exportsOnPage();
      if (options.length !== 1) return false;
      options[0].click();
      return true;
    }
  };
})()