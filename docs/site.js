/* Centralized polite status announcer for copy feedback */
var statusRegion = document.createElement('div');
statusRegion.className = 'visually-hidden';
statusRegion.setAttribute('aria-live', 'polite');
statusRegion.setAttribute('aria-atomic', 'true');
document.body.appendChild(statusRegion);

function announce(message) {
  statusRegion.textContent = '';
  requestAnimationFrame(function () {
    statusRegion.textContent = message;
  });
}

/* Copy buttons on all code blocks with disambiguated accessible names */
document.querySelectorAll('.code').forEach(function (box, index) {
  var pre = box.querySelector('pre');
  if (!pre) return;
  var button = document.createElement('button');
  button.type = 'button';
  button.className = 'copy';
  button.textContent = 'Copy';

  var contextLabel = box.dataset.copyLabel;
  if (!contextLabel) {
    var section = box.closest('section');
    var heading = section ? section.querySelector('h3, h2') : null;
    contextLabel = heading
      ? heading.textContent.replace(/\s+/g, ' ').trim() + ' block ' + (index + 1)
      : 'code block ' + (index + 1);
  }
  button.setAttribute('aria-label', 'Copy ' + contextLabel);

  button.addEventListener('click', function () {
    navigator.clipboard.writeText(pre.innerText.trim()).then(
      function () {
        button.textContent = 'Copied';
        announce('Copied ' + contextLabel);
      },
      function () {
        button.textContent = 'Select & copy';
        announce('Clipboard unavailable; select and copy manually');
      }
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

  dialog.addEventListener('close', function () {
    imgEl.removeAttribute('src');
    imgEl.alt = '';
  });

  if (closeBtn) {
    closeBtn.addEventListener('click', function () {
      dialog.close();
    });
  }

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
  var lockUntil = 0;

  function setActive(link) {
    links.forEach(function (a) { a.classList.remove('active'); });
    if (link) link.classList.add('active');
  }

  links.forEach(function (a) {
    var target = document.querySelector(a.getAttribute('href'));
    if (target) map.set(target, a);
    a.addEventListener('click', function () {
      lockUntil = Date.now() + 750;
      setActive(a);
    });
  });

  var io = new IntersectionObserver(function (entries) {
    if (Date.now() < lockUntil) return;
    entries.forEach(function (entry) {
      if (!entry.isIntersecting) return;
      setActive(map.get(entry.target));
    });
  }, { rootMargin: '-10% 0px -60% 0px', threshold: 0 });

  map.forEach(function (_, section) { io.observe(section); });
})();
