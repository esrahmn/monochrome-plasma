/* Monochrome Plasma docs interactions
   - Accessible status announcements for clipboard actions
   - Copy buttons on every code sheet
   - Hero Desktop Studio Stage view switcher
   - Accessible Distro Tabs with arrow/Home/End keyboard navigation
   - Live interactive install.sh CLI flag builder
   - Native <dialog closedby="any"> lightbox with Safari pointer fallback
   - Active step tracking on manual-install.html */

(function () {
  'use strict';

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

  function copyText(text, triggerButton, label) {
    if (!navigator.clipboard || !navigator.clipboard.writeText) {
      triggerButton.textContent = 'Select text';
      announce('Clipboard unavailable; select and copy manually');
      return;
    }
    navigator.clipboard.writeText(text).then(
      function () {
        var prev = triggerButton.textContent;
        triggerButton.textContent = 'Copied';
        announce('Copied ' + label);
        setTimeout(function () {
          triggerButton.textContent = prev;
        }, 1500);
      },
      function () {
        triggerButton.textContent = 'Select text';
        announce('Clipboard unavailable; select and copy manually');
      }
    );
  }

  /* 1. Copy buttons on all code sheets */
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
        ? heading.textContent.replace(/\s+/g, ' ').trim() + ' command ' + (index + 1)
        : 'command block ' + (index + 1);
    }
    button.setAttribute('aria-label', 'Copy ' + contextLabel);
    button.addEventListener('click', function () {
      copyText(pre.innerText.trim(), button, contextLabel);
    });
    box.appendChild(button);
  });

  /* 2. Hero Desktop Studio Stage switcher */
  (function () {
    var stageImg = document.getElementById('stage-img');
    var stageTrigger = document.getElementById('stage-trigger');
    var stageInspect = document.getElementById('stage-inspect');
    var buttons = Array.from(document.querySelectorAll('.stage-switches .stage-btn'));
    if (!stageImg || !buttons.length) return;

    function selectView(btn) {
      buttons.forEach(function (b) {
        b.setAttribute('aria-pressed', b === btn ? 'true' : 'false');
      });
      stageImg.src = btn.dataset.src;
      stageImg.alt = btn.dataset.alt || '';
      if (btn.dataset.width) stageImg.width = Number(btn.dataset.width);
      if (btn.dataset.height) stageImg.height = Number(btn.dataset.height);
      var cap = btn.dataset.caption || btn.textContent.trim();
      if (stageTrigger) stageTrigger.dataset.caption = cap;
      if (stageInspect) {
        stageInspect.dataset.caption = cap;
        stageInspect.dataset.src = btn.dataset.src;
        stageInspect.dataset.alt = btn.dataset.alt || '';
      }
      announce('Preview switched to ' + cap);
    }

    buttons.forEach(function (btn) {
      btn.addEventListener('click', function () {
        selectView(btn);
      });
    });
  })();

  /* 3. Accessible Distro Tabs */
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

  /* 4. Live Interactive CLI Flag Builder */
  (function () {
    var cmdEl = document.getElementById('builder-cmd');
    var copyBtn = document.getElementById('builder-copy');
    var resetBtn = document.getElementById('builder-reset');
    var chips = Array.from(document.querySelectorAll('.flag-chip'));
    if (!cmdEl || !chips.length) return;

    function updateCommand() {
      var active = chips
        .filter(function (c) { return c.getAttribute('aria-pressed') === 'true'; })
        .map(function (c) { return c.dataset.flag; });
      cmdEl.textContent = active.length ? './install.sh ' + active.join(' ') : './install.sh';
    }

    chips.forEach(function (chip) {
      chip.addEventListener('click', function () {
        var next = chip.getAttribute('aria-pressed') !== 'true';
        chip.setAttribute('aria-pressed', next ? 'true' : 'false');
        updateCommand();
      });
    });

    if (copyBtn) {
      copyBtn.addEventListener('click', function () {
        copyText(cmdEl.textContent.trim(), copyBtn, 'installer command');
      });
    }

    if (resetBtn) {
      resetBtn.addEventListener('click', function () {
        chips.forEach(function (c) {
          c.setAttribute('aria-pressed', c.dataset.flag === '--dry-run' ? 'true' : 'false');
        });
        updateCommand();
        announce('Reset installer flags to dry-run');
      });
    }

    updateCommand();
  })();

  /* 5. Native Modal Lightbox Dialog (Modern Web Guidance pattern + Safari fallback) */
  (function () {
    var dialog = document.getElementById('lightbox');
    if (!dialog) return;
    var titleEl = document.getElementById('lightbox-title');
    var imgEl = document.getElementById('lightbox-img');
    var closeBtn = dialog.querySelector('.lightbox-close');

    function openLightbox(src, alt, caption) {
      if (!src) return;
      titleEl.textContent = caption || alt || 'Screenshot';
      imgEl.src = src;
      imgEl.alt = alt || '';
      dialog.showModal();
    }

    document.querySelectorAll('[data-lightbox]').forEach(function (trigger) {
      trigger.addEventListener('click', function () {
        var img = trigger.querySelector('img');
        var src = trigger.dataset.src || (img ? (img.currentSrc || img.src) : '');
        var alt = trigger.dataset.alt || (img ? img.alt : '');
        var caption = trigger.dataset.caption || alt || 'Screenshot';
        openLightbox(src, alt, caption);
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
      var outside = function (e) {
        var r = dialog.getBoundingClientRect();
        return e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom;
      };
      var pressedOutside = false;
      dialog.addEventListener('pointerdown', function (e) {
        pressedOutside = outside(e);
      });
      dialog.addEventListener('pointerup', function (e) {
        if (pressedOutside && outside(e)) dialog.close();
      });
    }
  })();

  /* 6. Active Step TOC Tracking on manual-install.html */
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
        lockUntil = Date.now() + 700;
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

  /* 7. Showcase video playback (respects prefers-reduced-motion & manual pause) */
  (function () {
    var video = document.getElementById('showcase-video');
    var toggle = document.getElementById('video-toggle');
    var muteBtn = document.getElementById('video-mute');
    if (!video) return;

    var reducedMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    var userPaused = reducedMotion;

    function syncButton() {
      if (toggle) {
        var playing = !video.paused && !video.ended;
        toggle.textContent = playing ? 'Pause video' : 'Play video';
        toggle.setAttribute('aria-pressed', playing ? 'true' : 'false');
      }
      if (muteBtn) {
        var soundOn = !video.muted && video.volume > 0;
        muteBtn.textContent = soundOn ? 'Mute sound' : 'Unmute sound';
        muteBtn.setAttribute('aria-pressed', soundOn ? 'true' : 'false');
      }
    }

    video.addEventListener('play', syncButton);
    video.addEventListener('pause', syncButton);
    video.addEventListener('ended', syncButton);
    video.addEventListener('volumechange', syncButton);

    if (muteBtn) {
      muteBtn.addEventListener('click', function () {
        video.muted = !video.muted;
        if (!video.muted && video.volume === 0) video.volume = 1;
        if (!video.muted && video.paused) {
          userPaused = false;
          var p = video.play();
          if (p && typeof p.catch === 'function') p.catch(function () {});
        }
        syncButton();
      });
    }

    if (toggle) {
      toggle.addEventListener('click', function () {
        if (video.paused) {
          userPaused = false;
          var p = video.play();
          if (p && typeof p.catch === 'function') p.catch(function () {});
        } else {
          userPaused = true;
          video.pause();
        }
      });
    }

    if (!reducedMotion && 'IntersectionObserver' in window) {
      var vio = new IntersectionObserver(function (entries) {
        entries.forEach(function (entry) {
          if (entry.isIntersecting && !userPaused) {
            var p = video.play();
            if (p && typeof p.catch === 'function') p.catch(function () {});
          } else if (!entry.isIntersecting && !video.paused) {
            video.pause();
          }
        });
      }, { threshold: 0.35 });
      vio.observe(video);
    }

    syncButton();
  })();
})();
