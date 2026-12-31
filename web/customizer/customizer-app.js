const fieldsEl = document.getElementById('fields');
const statusEl = document.getElementById('status');
const regenBtn = document.getElementById('regen');
const cancelBtn = document.getElementById('cancel');
const drop = document.getElementById('drop');

let worker = null;
let nextId = 1;
const pending = new Map();
let schema = null;
let values = {};

function setStatus(text, kind) {
  statusEl.textContent = text;
  statusEl.className = 'status' + (kind ? ' ' + kind : '');
}

function spawnWorker() {
  if (worker) {
    worker.terminate();
    worker = null;
  }
  for (const [, rec] of pending) {
    rec.reject(new Error('worker respawned'));
  }
  pending.clear();
  worker = new Worker(new URL('./worker.js', import.meta.url), { type: 'module' });
  worker.onmessage = (ev) => {
    const msg = ev.data || {};
    const rec = pending.get(msg.id);
    if (!rec) return;
    pending.delete(msg.id);
    rec.resolve(msg);
  };
  worker.onerror = (ev) => {
    setStatus('Worker error: ' + (ev.message || 'unknown') + '. Respawned.', 'err');
    spawnWorker();
  };
  cancelBtn.disabled = false;
}

function call(type, extra, transfer) {
  const id = nextId++;
  return new Promise((resolve, reject) => {
    pending.set(id, { resolve, reject });
    worker.postMessage({ id, type, ...extra }, transfer || []);
  });
}

function fieldControl(key, prop, hint) {
  const wrap = document.createElement('label');
  wrap.className = 'field';
  const title = document.createElement('span');
  title.textContent = (hint && hint.label ? hint.label : key) + (hint && hint.unit ? ' (' + hint.unit + ')' : '');
  wrap.appendChild(title);

  if (hint && hint.read_only) {
    const ro = document.createElement('div');
    ro.className = 'derived';
    ro.textContent = String(values[key] ?? prop.default ?? hint.expr ?? '');
    wrap.appendChild(ro);
    return wrap;
  }

  if (prop.enum) {
    const sel = document.createElement('select');
    for (const choice of prop.enum) {
      const o = document.createElement('option');
      o.value = String(choice);
      o.textContent = String(choice);
      if (String(values[key]) === String(choice)) o.selected = true;
      sel.appendChild(o);
    }
    sel.addEventListener('change', () => {
      const n = Number(sel.value);
      values[key] = Number.isFinite(n) && String(n) === sel.value ? n : sel.value;
    });
    wrap.appendChild(sel);
    return wrap;
  }

  if (prop.type === 'boolean') {
    const cb = document.createElement('input');
    cb.type = 'checkbox';
    cb.checked = Boolean(values[key]);
    cb.addEventListener('change', () => { values[key] = cb.checked; });
    wrap.appendChild(cb);
    return wrap;
  }

  const min = prop.minimum;
  const max = prop.maximum;
  const step = prop.multipleOf || (hint && hint.step) || 0.1;
  const input = document.createElement('input');
  input.type = min != null && max != null ? 'range' : 'number';
  if (min != null) input.min = min;
  if (max != null) input.max = max;
  input.step = step;
  input.value = values[key];
  const readout = document.createElement('span');
  readout.textContent = String(values[key]);
  input.addEventListener('input', () => {
    values[key] = Number(input.value);
    readout.textContent = String(values[key]);
  });
  wrap.appendChild(input);
  wrap.appendChild(readout);
  return wrap;
}

function renderSchema(s) {
  schema = s;
  fieldsEl.innerHTML = '';
  values = {};
  const props = (s && s.properties) || {};
  const hints = (s && s['x-sx'] && s['x-sx'].params) || {};
  const keys = Object.keys(props);
  if (!keys.length) {
    fieldsEl.textContent = 'No exposed parameters.';
    regenBtn.disabled = true;
    return;
  }
  for (const key of keys) {
    const prop = props[key];
    const hint = hints[key] || {};
    values[key] = prop.default;
    fieldsEl.appendChild(fieldControl(key, prop, hint));
  }
  regenBtn.disabled = false;
}

async function onLoaded(msg) {
  if (!msg.ok) {
    setStatus((msg.code || 'error') + ': ' + (msg.message || msg.error || ''), 'err');
    regenBtn.disabled = true;
    return;
  }
  renderSchema(msg.schema);
  setStatus('Loaded. ' + Object.keys(values).length + ' parameters.', 'ok');
}

async function loadBytes(buf) {
  setStatus('Loading .sxp in worker…');
  const msg = await call('load_sxp', { bytes: buf }, [buf]);
  await onLoaded(msg);
}

document.getElementById('pick').addEventListener('click', () => {
  document.getElementById('file').click();
});
document.getElementById('file').addEventListener('change', async (ev) => {
  const f = ev.target.files && ev.target.files[0];
  if (!f) return;
  await loadBytes(await f.arrayBuffer());
});
document.getElementById('sample').addEventListener('click', async () => {
  setStatus('Building sample in worker…');
  const msg = await call('load_sample', {});
  await onLoaded(msg);
});

drop.addEventListener('dragover', (ev) => {
  ev.preventDefault();
  drop.classList.add('over');
});
drop.addEventListener('dragleave', () => drop.classList.remove('over'));
drop.addEventListener('drop', async (ev) => {
  ev.preventDefault();
  drop.classList.remove('over');
  const f = ev.dataTransfer.files && ev.dataTransfer.files[0];
  if (!f) return;
  await loadBytes(await f.arrayBuffer());
});

regenBtn.addEventListener('click', async () => {
  setStatus('Regenerating 3MF in worker…');
  regenBtn.disabled = true;
  const t0 = performance.now();
  try {
    const msg = await call('customize_3mf', { overrides: values });
    const dt = (performance.now() - t0).toFixed(0);
    if (!msg.ok) {
      setStatus((msg.code || 'rebuild.failed') + ': ' + (msg.message || JSON.stringify(msg.meta || {})), 'err');
      return;
    }
    const meta = msg.meta || {};
    const blob = new Blob([msg.bytes], { type: 'model/3mf' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = 'custom.3mf';
    a.click();
    URL.revokeObjectURL(a.href);
    setStatus(
      'ok  regen ' + (meta.regen_ms != null ? Number(meta.regen_ms).toFixed(1) : dt) + ' ms  ' +
        'bodies ' + (meta.body_count ?? '?') + '  triangles ' + (meta.triangle_count ?? '?') +
        '  volume ' + (meta.volume_mm3 != null ? Number(meta.volume_mm3).toFixed(1) + ' mm³' : '') +
        '  3mf ' + blob.size + ' B',
      'ok'
    );
  } catch (e) {
    setStatus(String(e), 'err');
  } finally {
    regenBtn.disabled = !schema;
  }
});

cancelBtn.addEventListener('click', () => {
  spawnWorker();
  setStatus('Worker terminated and respawned.', 'ok');
  regenBtn.disabled = !schema;
});

spawnWorker();
