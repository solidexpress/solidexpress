/* Dedicated customizer worker. WASM load, .sxp parse, schema, regen, 3MF. */

const PROTOCOL = ['load_sxp', 'load_sample', 'get_schema', 'customize_3mf', 'cancel'];

let modulePromise = null;
let sxpBytes = null;

function reply(id, payload, transfer) {
  self.postMessage({ id, ...payload }, transfer || []);
}

function fail(id, code, message) {
  reply(id, { ok: false, code, message, error: message });
}

async function getModule() {
  if (!modulePromise) {
    modulePromise = (async () => {
      const url = new URL('./sx_customizer.js', self.location.href);
      const mod = await import(url.href);
      const factory = mod.default || mod.createSxCustomizer;
      if (typeof factory !== 'function') {
        throw new Error('sx_customizer.js did not export createSxCustomizer');
      }
      return factory({
        locateFile: (name) => new URL('./' + name, self.location.href).href,
      });
    })();
  }
  return modulePromise;
}

function heapCopy(M, ptr, n) {
  return M.HEAPU8.slice(ptr, ptr + n);
}

function toPtr(M, bytes) {
  const p = M._malloc(bytes.byteLength);
  M.HEAPU8.set(new Uint8Array(bytes), p);
  return p;
}

async function schemaFromSxp(bytes) {
  const M = await getModule();
  const p = toPtr(M, bytes);
  const jsonPtr = M._sx_wasm_schema(p, bytes.byteLength);
  M._free(p);
  const text = M.UTF8ToString(jsonPtr);
  M._sx_wasm_free(jsonPtr);
  return JSON.parse(text);
}

async function customize(bytes, overrides) {
  const M = await getModule();
  const p = toPtr(M, bytes);
  const ov = JSON.stringify(overrides || {});
  const mfPtrPtr = M._malloc(4);
  const nPtr = M._malloc(4);
  const metaPtrPtr = M._malloc(4);
  const rc = M.ccall(
    'sx_wasm_customize_3mf',
    'number',
    ['number', 'number', 'string', 'number', 'number', 'number'],
    [p, bytes.byteLength, ov, mfPtrPtr, nPtr, metaPtrPtr]
  );
  M._free(p);
  const mfPtr = M.getValue(mfPtrPtr, 'i32');
  const n = M.getValue(nPtr, 'i32');
  const metaPtr = M.getValue(metaPtrPtr, 'i32');
  M._free(mfPtrPtr);
  M._free(nPtr);
  M._free(metaPtrPtr);
  const meta = JSON.parse(M.UTF8ToString(metaPtr));
  M._sx_wasm_free(metaPtr);
  let mf = null;
  if (mfPtr && n > 0) {
    mf = heapCopy(M, mfPtr, n);
    M._sx_wasm_free(mfPtr);
  }
  return { rc, meta, mf };
}

self.onmessage = async (ev) => {
  const msg = ev.data || {};
  const { id, type } = msg;
  try {
    if (type === 'cancel') {
      // Host terminates this worker; this is a no-op if the message arrives.
      reply(id, { ok: true, cancelled: true });
      return;
    }
    if (type === 'load_sxp') {
      sxpBytes = msg.bytes instanceof ArrayBuffer ? new Uint8Array(msg.bytes) : new Uint8Array(msg.bytes || []);
      const schema = await schemaFromSxp(sxpBytes);
      if (schema && schema.ok === false) {
        fail(id, schema.code || 'load.failed', schema.message || schema.error || 'load failed');
        return;
      }
      reply(id, { ok: true, schema });
      return;
    }
    if (type === 'load_sample') {
      const M = await getModule();
      const nPtr = M._malloc(4);
      const ptr = M._sx_wasm_sample_sxp(nPtr);
      const n = M.getValue(nPtr, 'i32');
      M._free(nPtr);
      if (!ptr || n <= 0) {
        fail(id, 'sample.failed', 'could not build sample .sxp');
        return;
      }
      sxpBytes = heapCopy(M, ptr, n);
      M._sx_wasm_free(ptr);
      const schema = await schemaFromSxp(sxpBytes);
      reply(id, { ok: true, schema, sample: true });
      return;
    }
    if (type === 'get_schema') {
      if (!sxpBytes) {
        fail(id, 'load.required', 'load a .sxp first');
        return;
      }
      const schema = await schemaFromSxp(sxpBytes);
      reply(id, { ok: true, schema });
      return;
    }
    if (type === 'customize_3mf') {
      if (!sxpBytes) {
        fail(id, 'load.required', 'load a .sxp first');
        return;
      }
      const { rc, meta, mf } = await customize(sxpBytes, msg.overrides || {});
      const ok = rc === 0 && meta && meta.ok !== false;
      reply(id, {
        ok,
        code: meta.code,
        message: meta.message || meta.error || '',
        meta,
        bytes: ok ? mf.buffer : null,
      }, ok && mf ? [mf.buffer] : []);
      return;
    }
    fail(id, 'protocol.unknown', 'unknown message type: ' + type + ' (want ' + PROTOCOL.join(', ') + ')');
  } catch (e) {
    const text = String(e && e.message ? e.message : e);
    const missing = /Failed to fetch|404|sx_customizer/.test(text);
    fail(id, missing ? 'wasm.missing' : 'worker.failed', text);
  }
};
