(() => {
  const html = document.documentElement;
  const themeToggle = document.getElementById('themeToggle');
  const savedTheme = localStorage.getItem('mymuse_site_theme');
  if (savedTheme === 'light' || savedTheme === 'dark') {
    html.dataset.theme = savedTheme;
  }

  const updateThemeLabel = () => {
    const isDark = html.dataset.theme !== 'light';
    themeToggle.setAttribute(
      'aria-label',
      isDark ? 'Switch to light theme' : 'Switch to dark theme'
    );
  };
  updateThemeLabel();

  themeToggle.addEventListener('click', () => {
    const next = html.dataset.theme === 'light' ? 'dark' : 'light';
    html.dataset.theme = next;
    localStorage.setItem('mymuse_site_theme', next);
    updateThemeLabel();
  });

  // OS-aware hero CTA
  const ua = navigator.userAgent.toLowerCase();
  const primaryCta = document.getElementById('primaryCta');
  const primaryLabel = document.getElementById('primaryCtaLabel');
  if (ua.includes('windows') && !ua.includes('android')) {
    primaryCta.href = '#download';
    primaryCta.removeAttribute('download');
    primaryLabel.textContent = 'Get MyMuse for Windows & Android';
  }

  // Interactive Dual-Device Preview Player
  const tracks = [
    {
      title: 'Warm Horizon',
      artist: 'MyMuse Lab',
      duration: 142,
      freq: 220,
      gradient: 'linear-gradient(135deg, #6c3428, #ff6b4a 65%, #f4b860)',
      liked: true,
    },
    {
      title: '夜明け (Dawn)',
      artist: 'テスト音楽',
      duration: 196,
      freq: 246.94,
      gradient: 'linear-gradient(135deg, #2d4059, #ea5455 70%, #f4b860)',
      liked: false,
    },
    {
      title: 'Drift Signal',
      artist: 'Studio North',
      duration: 164,
      freq: 196,
      gradient: 'linear-gradient(135deg, #3a4f41, #b97a56 75%, #f4b860)',
      liked: true,
    },
    {
      title: 'Quick Spark',
      artist: 'MyMuse Lab',
      duration: 24,
      freq: 261.63,
      gradient: 'linear-gradient(135deg, #4a314d, #a86464 75%, #ff8c61)',
      liked: false,
    },
  ];

  const repeatModes = ['off', 'all', 'one'];
  let idx = 0;
  let playing = false;
  let pos = 39;
  let repeatIdx = 0;
  let timer = null;
  let audioEnabled = false;
  let audioCtx = null;
  let activeOsc = null;
  let activeGain = null;

  const listEl = document.getElementById('demoTrackList');
  const mockTitle = document.getElementById('mockTitle');
  const mockArtist = document.getElementById('mockArtist');
  const mockArt = document.getElementById('mockArt');
  const mockLike = document.getElementById('mockLike');
  const mockPlay = document.getElementById('mockPlay');
  const mockPrev = document.getElementById('mockPrev');
  const mockNext = document.getElementById('mockNext');
  const mockRepeat = document.getElementById('mockRepeat');
  const mockSeek = document.getElementById('mockSeek');
  const mockElapsed = document.getElementById('mockElapsed');
  const mockRemain = document.getElementById('mockRemain');
  const phoneTitle = document.getElementById('phoneTitle');
  const phoneArtist = document.getElementById('phoneArtist');
  const phoneArt = document.getElementById('phoneArt');
  const phoneProgress = document.getElementById('phoneProgress');
  const phoneStatus = document.getElementById('phoneStatus');
  const soundToggle = document.getElementById('soundToggle');
  const heroStage = document.querySelector('.hero-stage');

  const fmt = (s) => {
    const clamped = Math.max(0, Math.floor(s));
    const m = Math.floor(clamped / 60);
    const sec = String(clamped % 60).padStart(2, '0');
    return `${m}:${sec}`;
  };

  const stopTone = () => {
    if (activeGain && audioCtx) {
      try {
        activeGain.gain.setTargetAtTime(0, audioCtx.currentTime, 0.06);
      } catch (_) {}
    }
    if (activeOsc) {
      try {
        activeOsc.stop(audioCtx.currentTime + 0.12);
      } catch (_) {}
      activeOsc = null;
    }
  };

  const startTone = (freq) => {
    if (!audioEnabled || !playing) return;
    stopTone();
    if (!audioCtx) {
      const Ctx = window.AudioContext || window.webkitAudioContext;
      if (!Ctx) return;
      audioCtx = new Ctx();
    }
    if (audioCtx.state === 'suspended') audioCtx.resume();
    const osc = audioCtx.createOscillator();
    const gain = audioCtx.createGain();
    osc.type = 'sine';
    osc.frequency.value = freq;
    gain.gain.value = 0.001;
    osc.connect(gain);
    gain.connect(audioCtx.destination);
    osc.start();
    gain.gain.setTargetAtTime(0.035, audioCtx.currentTime, 0.08);
    activeOsc = osc;
    activeGain = gain;
  };

  const renderTracks = () => {
    listEl.innerHTML = '';
    tracks.forEach((t, i) => {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = `demo-row${i === idx ? ' active' : ''}`;
      btn.setAttribute('role', 'option');
      btn.setAttribute('aria-selected', String(i === idx));
      btn.innerHTML =
        `<span class="title-cell">${t.title}</span>` +
        `<span class="muted">${t.artist}</span>` +
        `<span class="time">${fmt(t.duration)}</span>`;
      btn.addEventListener('click', () => {
        idx = i;
        pos = 0;
        playing = true;
        syncUI();
        startTone(t.freq);
        restartTimer();
      });
      listEl.appendChild(btn);
    });
  };

  const syncUI = () => {
    const t = tracks[idx];
    const pct = t.duration > 0 ? Math.min(100, (pos / t.duration) * 100) : 0;
    mockTitle.textContent = t.title;
    mockArtist.textContent = t.artist;
    mockArt.style.background = t.gradient;
    phoneTitle.textContent = t.title;
    phoneArtist.textContent = t.artist;
    phoneArt.style.background = t.gradient;
    phoneProgress.style.width = `${pct}%`;
    mockSeek.value = String(Math.round(pct));
    mockElapsed.textContent = fmt(pos);
    mockRemain.textContent = `-${fmt(t.duration - pos)}`;
    mockLike.setAttribute('aria-pressed', String(t.liked));
    mockLike.textContent = t.liked ? '♥' : '♡';
    mockPlay.textContent = playing ? '❚❚' : '▶';
    mockPlay.setAttribute('aria-label', playing ? 'Pause preview' : 'Play preview');
    const rm = repeatModes[repeatIdx];
    mockRepeat.classList.toggle('is-on', rm !== 'off');
    mockRepeat.textContent = rm === 'one' ? '↻¹' : '↻';
    phoneStatus.textContent = `Repeat ${rm} · Offline`;
    heroStage.classList.toggle('is-playing', playing);
    renderTracks();
  };

  const restartTimer = () => {
    clearInterval(timer);
    if (!playing) return;
    timer = setInterval(() => {
      pos += 1;
      const t = tracks[idx];
      if (pos >= t.duration) {
        if (repeatModes[repeatIdx] === 'one') {
          pos = 0;
        } else if (idx + 1 < tracks.length) {
          idx += 1;
          pos = 0;
          startTone(tracks[idx].freq);
        } else if (repeatModes[repeatIdx] === 'all') {
          idx = 0;
          pos = 0;
          startTone(tracks[idx].freq);
        } else {
          playing = false;
          pos = 0;
          stopTone();
          clearInterval(timer);
        }
      }
      syncUI();
    }, 1000);
  };

  mockPlay.addEventListener('click', () => {
    playing = !playing;
    if (playing) {
      startTone(tracks[idx].freq);
    } else {
      stopTone();
    }
    syncUI();
    restartTimer();
  });

  mockNext.addEventListener('click', () => {
    idx = (idx + 1) % tracks.length;
    pos = 0;
    syncUI();
    if (playing) startTone(tracks[idx].freq);
  });

  mockPrev.addEventListener('click', () => {
    if (pos > 3) {
      pos = 0;
    } else {
      idx = (idx - 1 + tracks.length) % tracks.length;
      pos = 0;
    }
    syncUI();
    if (playing) startTone(tracks[idx].freq);
  });

  mockRepeat.addEventListener('click', () => {
    repeatIdx = (repeatIdx + 1) % repeatModes.length;
    syncUI();
  });

  mockLike.addEventListener('click', () => {
    tracks[idx].liked = !tracks[idx].liked;
    syncUI();
  });

  mockSeek.addEventListener('input', (e) => {
    const pct = Number(e.target.value) / 100;
    pos = Math.round(tracks[idx].duration * pct);
    syncUI();
  });

  soundToggle.addEventListener('click', () => {
    audioEnabled = !audioEnabled;
    soundToggle.setAttribute('aria-pressed', String(audioEnabled));
    soundToggle.textContent = audioEnabled ? 'Audio On' : 'Audio Off';
    if (audioEnabled && playing) {
      startTone(tracks[idx].freq);
    } else {
      stopTone();
    }
  });

  syncUI();

  // Sound Capsule decorative bar series
  const capsuleBars = document.getElementById('capsuleBars');
  const heights = [22, 48, 34, 66, 18, 74, 58, 92, 40, 28, 62, 84, 46, 70, 38, 96, 54, 64];
  heights.forEach((h) => {
    const bar = document.createElement('div');
    bar.className = 'cap-bar';
    bar.style.height = `${h}%`;
    capsuleBars.appendChild(bar);
  });

  // FAQ accordion
  document.querySelectorAll('.faq-q').forEach((btn) => {
    btn.addEventListener('click', () => {
      const expanded = btn.getAttribute('aria-expanded') === 'true';
      btn.setAttribute('aria-expanded', String(!expanded));
      btn.nextElementSibling.hidden = expanded;
    });
  });

  // Copy buttons + toast feedback
  const toast = document.getElementById('toast');
  let toastTimer = null;
  const showToast = (msg) => {
    toast.textContent = msg;
    toast.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => {
      toast.hidden = true;
    }, 2400);
  };

  document.querySelectorAll('[data-copy]').forEach((btn) => {
    btn.addEventListener('click', async () => {
      const text = btn.getAttribute('data-copy');
      try {
        await navigator.clipboard.writeText(text);
        showToast('Copied to clipboard');
      } catch (_) {
        showToast('Copy failed — select text manually');
      }
    });
  });
})();
