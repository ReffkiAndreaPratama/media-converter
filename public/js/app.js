/* Media Converter - logika */
(function () {
  'use strict';

  const state = { presets: [], logs: {} };

  const $ = (sel) => document.querySelector(sel);
  const esc = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  }[c]));

  function fmtBytes(n) {
    n = Number(n) || 0;
    if (n < 1024 * 1024) return (n / 1024).toFixed(0) + ' KB';
    if (n < 1024 * 1024 * 1024) return (n / 1024 / 1024).toFixed(1) + ' MB';
    return (n / 1024 / 1024 / 1024).toFixed(2) + ' GB';
  }

  let toastTimer = null;
  function toast(message, isError) {
    const el = $('#toast');
    el.textContent = message;
    el.classList.toggle('error', !!isError);
    el.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.remove('show'), 2400);
  }

  async function api(url, opts) {
    const res = await fetch(url, opts);
    const data = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(data.message || 'HTTP ' + res.status);
    return data;
  }

  // ---------------- preset ----------------
  async function loadPresets() {
    try {
      const data = await api('/api/presets');
      state.presets = data.presets || [];
      $('#presetSelect').innerHTML = state.presets.map((p) => `<option value="${esc(p.id)}">${esc(p.label)}</option>`).join('');
    } catch (err) {
      toast('Gagal memuat preset', true);
    }
  }

  // ---------------- unggah & antre ----------------
  function uploadOne(file, preset) {
    return new Promise((resolve) => {
      const item = document.createElement('div');
      item.className = 'upload-item';
      item.innerHTML = `<span class="name">${esc(file.name)}</span><span class="status">mengirim…</span>`;
      $('#uploadList').prepend(item);

      const xhr = new XMLHttpRequest();
      xhr.open('PUT', '/api/upload?name=' + encodeURIComponent(file.name));
      xhr.onload = async () => {
        let data = {};
        try { data = JSON.parse(xhr.responseText); } catch (err) { /* diabaikan */ }
        if (xhr.status >= 200 && xhr.status < 300 && data.ok) {
          try {
            await api('/api/jobs', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ file: data.name, preset }),
            });
            item.querySelector('.status').textContent = 'masuk antrean';
            item.classList.add('done');
            loadQueue();
          } catch (err) {
            item.querySelector('.status').textContent = 'gagal: ' + err.message;
            item.classList.add('fail');
          }
        } else {
          item.querySelector('.status').textContent = 'gagal unggah';
          item.classList.add('fail');
        }
        resolve();
      };
      xhr.onerror = () => {
        item.querySelector('.status').textContent = 'gagal unggah';
        item.classList.add('fail');
        resolve();
      };
      xhr.send(file);
    });
  }

  $('#fileInput').addEventListener('change', async () => {
    const preset = $('#presetSelect').value;
    const files = [...$('#fileInput').files];
    $('#fileInput').value = '';
    if (!preset || !files.length) return;
    for (const file of files) {
      await uploadOne(file, preset);
    }
    toast(files.length + ' file diproses');
  });

  // ---------------- antrean ----------------
  async function loadQueue() {
    try {
      const data = await api('/api/jobs');
      const items = data.items || [];
      const target = $('#queue');
      if (!items.length) {
        target.innerHTML = '<p class="empty">Antrean kosong.</p>';
      } else {
        target.innerHTML = items.map((item) => `
          <div class="job">
            <div class="head">
              <span class="status ${esc(item.status)}">${esc(item.status)}</span>
              <span class="url">${esc(item.file)} → ${esc(item.preset)}</span>
            </div>
            <div class="actions">
              <button class="btn btn-small" data-log="${esc(item.id)}">Log</button>
              ${item.status !== 'running' ? `<button class="btn btn-small btn-danger" data-del="${esc(item.id)}">Hapus</button>` : ''}
            </div>
            ${state.logs[item.id] !== undefined ? `<pre class="log">${esc(state.logs[item.id] || '(kosong)')}</pre>` : ''}
          </div>`).join('');
        target.querySelectorAll('[data-log]').forEach((btn) => {
          btn.addEventListener('click', async () => {
            const id = btn.dataset.log;
            if (state.logs[id] !== undefined) { delete state.logs[id]; loadQueue(); return; }
            try {
              const log = await api('/api/log?id=' + encodeURIComponent(id));
              state.logs[id] = log.log;
              loadQueue();
            } catch (err) { toast('Gagal memuat log', true); }
          });
        });
        target.querySelectorAll('[data-del]').forEach((btn) => {
          btn.addEventListener('click', async () => {
            try {
              await api('/api/jobs?id=' + encodeURIComponent(btn.dataset.del), { method: 'DELETE' });
              loadQueue();
            } catch (err) { toast('Gagal menghapus', true); }
          });
        });
      }
      loadOutputs();
    } catch (err) {
      $('#queue').innerHTML = '<p class="empty">Gagal memuat antrean.</p>';
    }
  }

  // ---------------- hasil ----------------
  async function loadOutputs() {
    try {
      const data = await api('/api/outputs');
      const files = data.files || [];
      $('#outputs').innerHTML = files.length
        ? files.map((f) => `
          <div class="file-item">
            <span class="ext">${esc((f.name.split('.').pop() || '?').slice(0, 4))}</span>
            <span class="meta"><div class="name">${esc(f.name)}</div><div class="sub">${fmtBytes(f.size)} · ${esc(f.modified)}</div></span>
            <a class="btn btn-small" href="/output/${encodeURIComponent(f.name)}">Unduh</a>
          </div>`).join('')
        : '<p class="empty">Belum ada hasil.</p>';
    } catch (err) { /* diabaikan */ }
  }

  $('#refreshBtn').addEventListener('click', loadQueue);

  function tickClock() {
    const now = new Date();
    $('#clock').textContent = String(now.getHours()).padStart(2, '0') + ':' + String(now.getMinutes()).padStart(2, '0');
  }

  tickClock();
  setInterval(tickClock, 15000);
  loadPresets();
  loadQueue();
  setInterval(loadQueue, 3000);
})();
