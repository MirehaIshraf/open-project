{{flutter_js}}
{{flutter_build_config}}

(() => {
  const opening = document.getElementById('opening');
  const trouble = document.getElementById('trouble');
  const explain = (words) => {
    trouble.textContent = words;
    trouble.hidden = false;
  };
  const slow = setTimeout(
    () => explain('Still opening. If nothing happens, reload the page.'),
    20000,
  );

  addEventListener('flutter-first-frame', () => {
    clearTimeout(slow);
    opening.classList.add('gone');
    setTimeout(() => opening.remove(), 500);
    keepACopy();
  }, { once: true });

  // What was needed to open the app is kept, so it opens without a connection.
  async function keepACopy() {
    if (!('serviceWorker' in navigator)) return;
    try {
      await navigator.serviceWorker.register('offline.js');
      const { active } = await navigator.serviceWorker.ready;
      const used = performance.getEntriesByType('resource')
        .map((entry) => entry.name)
        .filter((name) => name.startsWith('http'));
      active.postMessage([document.baseURI, ...used]);
    } catch (problem) {
      console.info('Bucket will need a connection to open:', problem);
    }
  }

  _flutter.loader.load().catch((problem) => {
    clearTimeout(slow);
    console.error(problem);
    explain('Bucket could not open. Check the connection, then reload the page.');
  });
})();
