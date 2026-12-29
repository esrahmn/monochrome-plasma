/* Copy buttons on all code blocks */
document.querySelectorAll('.code').forEach(function (box) {
  var pre = box.querySelector('pre');
  if (!pre) return;
  var button = document.createElement('button');
  button.type = 'button';
  button.className = 'copy';
  button.textContent = 'Copy';
  button.addEventListener('click', function () {
    navigator.clipboard.writeText(pre.innerText.trim()).then(
      function () { button.textContent = 'Copied'; },
      function () { button.textContent = 'Select & copy'; }
    ).finally(function () {
      setTimeout(function () { button.textContent = 'Copy'; }, 1500);
    });
  });
  box.appendChild(button);
});

/* Accessible Distro Tabs on Overview */
document.querySelectorAll('[data-tabs]').forEach(function (group) {
  var tabs = Array.from(group.querySelectorAll('[role="tab"]'));
  var panels = Array.from(group.querySelectorAll('[role="tabpanel"]'));

  function activate(tab, moveFocus) {
    tabs.forEach(function (t) {
      var selected = t === tab;
      t.setAttribute('aria-selected', selected ? 'true' : 'false');
      t.tabIndex = selected ? 0 : -1;
    });
    panels.forEach(function (p) {
      p.hidden = p.id !== tab.getAttribute('aria-controls');
    });
    if (moveFocus) tab.focus();
  }

  tabs.forEach(function (tab, idx) {
    tab.addEventListener('click', function () {
      activate(tab, false);
    });
    tab.addEventListener('keydown', function (e) {
      if (e.key === 'ArrowRight') {
        e.preventDefault();
        activate(tabs[(idx + 1) % tabs.length], true);
      } else if (e.key === 'ArrowLeft') {
        e.preventDefault();
        activate(tabs[(idx - 1 + tabs.length) % tabs.length], true);
      } else if (e.key === 'Home') {
        e.preventDefault();
        activate(tabs[0], true);
      } else if (e.key === 'End') {
        e.preventDefault();
        activate(tabs[tabs.length - 1], true);
      }
    });
  });
});

/* Native Lightbox Dialog with Safari closedby fallback */
(function () {
  var dialog = document.getElementById('lightbox');
  if (!dialog) return;
  var titleEl = document.getElementById('lightbox-title');
  var imgEl = document.getElementById('lightbox-img');
  var closeBtn = dialog.querySelector('.lightbox-close');

  document.querySelectorAll('.shot-trigger').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var img = btn.querySelector('img');
      if (!img) return;
      titleEl.textContent = btn.dataset.caption || img.alt || 'Screenshot';
      imgEl.src = img.currentSrc || img.src;
      imgEl.alt = img.alt || '';
      dialog.showModal();
    });
  });

  if (closeBtn) {
    closeBtn.addEventListener('click', function () {
      dialog.close();
    });
  }

  /* Fallback for browsers without closedby="any" support (e.g. Safari) */
  if (!('closedBy' in HTMLDialogElement.prototype)) {
    dialog.addEventListener('click', function (event) {
      if (event.target !== dialog) return;
      var rect = dialog.getBoundingClientRect();
      var inside = (
        rect.top <= event.clientY &&
        event.clientY <= rect.top + rect.height &&
        rect.left <= event.clientX &&
        event.clientX <= rect.left + rect.width
      );
      if (!inside) dialog.close();
    });
  }
})();

/* Active TOC tracking on Manual Guide */
(function () {
  var links = Array.from(document.querySelectorAll('.toc a[href^="#"]'));
  if (!links.length || !('IntersectionObserver' in window)) return;

  var map = new Map();
  links.forEach(function (a) {
    var target = document.querySelector(a.getAttribute('href'));
    if (target) map.set(target, a);
  });

  var io = new IntersectionObserver(function (entries) {
    entries.forEach(function (entry) {
      if (!entry.isIntersecting) return;
      links.forEach(function (a) { a.classList.remove('active'); });
      var activeLink = map.get(entry.target);
      if (activeLink) activeLink.classList.add('active');
    });
  }, { rootMargin: '-20% 0px -65% 0px', threshold: 0 });

  map.forEach(function (_, section) { io.observe(section); });
})();
