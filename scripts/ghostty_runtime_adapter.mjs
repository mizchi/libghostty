import fs from "node:fs/promises";

async function readBytes(pathOrUrl) {
  if (/^https?:\/\//.test(pathOrUrl)) {
    const response = await fetch(pathOrUrl);
    if (!response.ok) {
      throw new Error(`failed to fetch ${pathOrUrl}: ${response.status}`);
    }
    return new Uint8Array(await response.arrayBuffer());
  }
  return new Uint8Array(await fs.readFile(pathOrUrl));
}

export async function loadGhosttyRuntime(pathOrUrl) {
  const wasmBytes = await readBytes(pathOrUrl);
  let runtime = null;
  const imports = {
    env: {
      log: (ptr, len) => {
        if (!runtime || !runtime.memory || !ptr || !len) return;
        const text = runtime.decoder.decode(
          new Uint8Array(runtime.memory.buffer, ptr, len),
        );
        console.debug(`[ghostty.wasm] ${text}`);
      },
    },
  };
  const { instance } = await WebAssembly.instantiate(wasmBytes, imports);
  const exports = instance.exports;
  const memory = exports.memory;
  if (!memory) {
    throw new Error("ghostty runtime is missing exported memory");
  }
  const encoder = new TextEncoder();
  const decoder = new TextDecoder();
  const readCString = (ptr) => {
    const bytes = new Uint8Array(memory.buffer);
    let end = ptr >>> 0;
    while (end < bytes.length && bytes[end] !== 0) {
      end += 1;
    }
    return decoder.decode(bytes.subarray(ptr, end));
  };
  const typeJsonPtr = exports.ghostty_type_json();
  const typeLayout = JSON.parse(readCString(typeJsonPtr));
  const fieldInfo = (structName, fieldName) => {
    const struct = typeLayout[structName];
    if (!struct?.fields?.[fieldName]) {
      throw new Error(`missing ABI layout for ${structName}.${fieldName}`);
    }
    return struct.fields[fieldName];
  };
  const structSize = (structName) => {
    const struct = typeLayout[structName];
    if (!struct?.size) {
      throw new Error(`missing ABI layout for ${structName}`);
    }
    return struct.size >>> 0;
  };
  const makeView = (ptr, len) => new DataView(memory.buffer, ptr, len);
  const readRaw = (view, type, offset, size) => {
    switch (type) {
      case "u8":
      case "bool":
        return view.getUint8(offset);
      case "u16":
        return view.getUint16(offset, true);
      case "i32":
        return view.getInt32(offset, true);
      case "u32":
      case "enum":
        return view.getUint32(offset, true);
      case "u64":
      case "usize":
      case "ptr":
      case "pointer":
      case "opaque":
        return size === 8
          ? Number(view.getBigUint64(offset, true))
          : view.getUint32(offset, true);
      default:
        throw new Error(`unsupported ABI field type ${type}`);
    }
  };
  const writeRaw = (view, type, offset, size, value) => {
    switch (type) {
      case "u8":
      case "bool":
        view.setUint8(offset, value ? 1 : 0);
        return;
      case "u16":
        view.setUint16(offset, value, true);
        return;
      case "i32":
        view.setInt32(offset, value, true);
        return;
      case "u32":
      case "enum":
        view.setUint32(offset, value >>> 0, true);
        return;
      case "u64":
      case "usize":
      case "ptr":
      case "pointer":
      case "opaque":
        if (size === 8) {
          view.setBigUint64(offset, BigInt(value), true);
        } else {
          view.setUint32(offset, value >>> 0, true);
        }
        return;
      default:
        throw new Error(`unsupported ABI field type ${type}`);
    }
  };
  const readField = (view, structName, fieldName, baseOffset = 0) => {
    const field = fieldInfo(structName, fieldName);
    return readRaw(view, field.type, baseOffset + field.offset, field.size);
  };
  const writeField = (view, structName, fieldName, value, baseOffset = 0) => {
    const field = fieldInfo(structName, fieldName);
    writeRaw(view, field.type, baseOffset + field.offset, field.size, value);
  };
  const allocBytes = (len) => exports.ghostty_wasm_alloc_u8_array(len >>> 0) >>> 0;
  const freeBytes = (ptr, len) => {
    if (ptr) exports.ghostty_wasm_free_u8_array(ptr >>> 0, len >>> 0);
  };
  const allocOpaque = () => exports.ghostty_wasm_alloc_opaque() >>> 0;
  const freeOpaque = (ptr) => {
    if (ptr) exports.ghostty_wasm_free_opaque(ptr >>> 0);
  };
  const allocUsize = () => exports.ghostty_wasm_alloc_usize() >>> 0;
  const freeUsize = (ptr) => {
    if (ptr) exports.ghostty_wasm_free_usize(ptr >>> 0);
  };
  const readPointer = (ptr) => makeView(ptr >>> 0, 4).getUint32(0, true) >>> 0;
  const readUsize = (ptr) => makeView(ptr >>> 0, 4).getUint32(0, true) >>> 0;
  const readGhosttyString = (ptr) => {
    const size = structSize("GhosttyString");
    const view = makeView(ptr >>> 0, size);
    const dataPtr = readField(view, "GhosttyString", "ptr");
    const dataLen = readField(view, "GhosttyString", "len");
    if (!dataPtr || !dataLen) return "";
    return decoder.decode(new Uint8Array(memory.buffer, dataPtr, dataLen));
  };
  const writeBuffer = (bytes) => {
    const ptr = allocBytes(bytes.length);
    new Uint8Array(memory.buffer).set(bytes, ptr);
    return ptr;
  };
  const withTerminalString = (terminal, dataKind) => {
    const size = structSize("GhosttyString");
    const ptr = allocBytes(size);
    try {
      new Uint8Array(memory.buffer, ptr, size).fill(0);
      const result = exports.ghostty_terminal_get(terminal.termPtr, dataKind, ptr);
      if (result !== 0) return "";
      return readGhosttyString(ptr);
    } finally {
      freeBytes(ptr, size);
    }
  };
  const withTerminalU16 = (terminal, dataKind) => {
    const ptr = allocBytes(2);
    try {
      const result = exports.ghostty_terminal_get(terminal.termPtr, dataKind, ptr);
      if (result !== 0) return 0;
      return makeView(ptr, 2).getUint16(0, true);
    } finally {
      freeBytes(ptr, 2);
    }
  };

  runtime = {
    pathOrUrl,
    exports,
    memory,
    encoder,
    decoder,
    createTerminal(cols, rows, maxScrollback) {
      const optsSize = structSize("GhosttyTerminalOptions");
      const optsPtr = allocBytes(optsSize);
      new Uint8Array(memory.buffer, optsPtr, optsSize).fill(0);
      const optsView = makeView(optsPtr, optsSize);
      writeField(optsView, "GhosttyTerminalOptions", "cols", cols);
      writeField(optsView, "GhosttyTerminalOptions", "rows", rows);
      writeField(optsView, "GhosttyTerminalOptions", "max_scrollback", maxScrollback);
      const outPtr = allocOpaque();
      try {
        const result = exports.ghostty_terminal_new(0, outPtr, optsPtr);
        if (result !== 0) return null;
        return { runtime, termPtr: readPointer(outPtr) };
      } finally {
        freeOpaque(outPtr);
        freeBytes(optsPtr, optsSize);
      }
    },
    closeTerminal(terminal) {
      exports.ghostty_terminal_free(terminal.termPtr);
    },
    writeTerminal(terminal, value) {
      const bytes = value instanceof Uint8Array ? value : Uint8Array.from(value);
      const ptr = writeBuffer(bytes);
      try {
        exports.ghostty_terminal_vt_write(terminal.termPtr, ptr, bytes.length);
      } finally {
        freeBytes(ptr, bytes.length);
      }
    },
    resetTerminal(terminal) {
      exports.ghostty_terminal_reset(terminal.termPtr);
    },
    resizeTerminal(terminal, cols, rows, cellWidthPx, cellHeightPx) {
      return exports.ghostty_terminal_resize(
        terminal.termPtr,
        cols,
        rows,
        cellWidthPx,
        cellHeightPx,
      ) === 0;
    },
    terminalCols(terminal) {
      return withTerminalU16(terminal, 1);
    },
    terminalRows(terminal) {
      return withTerminalU16(terminal, 2);
    },
    terminalTitle(terminal) {
      return withTerminalString(terminal, 12);
    },
    terminalPwd(terminal) {
      return withTerminalString(terminal, 13);
    },
    formatTerminal(terminal, emit, trim, unwrap) {
      const optsSize = structSize("GhosttyFormatterTerminalOptions");
      const optsPtr = allocBytes(optsSize);
      new Uint8Array(memory.buffer, optsPtr, optsSize).fill(0);
      const view = makeView(optsPtr, optsSize);
      writeField(view, "GhosttyFormatterTerminalOptions", "size", optsSize);
      writeField(view, "GhosttyFormatterTerminalOptions", "emit", emit);
      writeField(view, "GhosttyFormatterTerminalOptions", "unwrap", unwrap);
      writeField(view, "GhosttyFormatterTerminalOptions", "trim", trim);
      const extraOffset = fieldInfo("GhosttyFormatterTerminalOptions", "extra").offset;
      const extraSize = structSize("GhosttyFormatterTerminalExtra");
      writeField(view, "GhosttyFormatterTerminalExtra", "size", extraSize, extraOffset);
      const screenOffset = fieldInfo("GhosttyFormatterTerminalExtra", "screen").offset;
      const screenSize = structSize("GhosttyFormatterScreenExtra");
      writeField(
        view,
        "GhosttyFormatterScreenExtra",
        "size",
        screenSize,
        extraOffset + screenOffset,
      );
      const formatterPtrPtr = allocOpaque();
      try {
        const created = exports.ghostty_formatter_terminal_new(
          0,
          formatterPtrPtr,
          terminal.termPtr,
          optsPtr,
        );
        if (created !== 0) return "";
        const formatterPtr = readPointer(formatterPtrPtr);
        const outPtrPtr = allocOpaque();
        const outLenPtr = allocUsize();
        try {
          const formatted = exports.ghostty_formatter_format_alloc(
            formatterPtr,
            0,
            outPtrPtr,
            outLenPtr,
          );
          if (formatted !== 0) return "";
          const outPtr = readPointer(outPtrPtr);
          const outLen = readUsize(outLenPtr);
          const text = decoder.decode(new Uint8Array(memory.buffer, outPtr, outLen));
          exports.ghostty_free(0, outPtr, outLen);
          return text;
        } finally {
          freeOpaque(outPtrPtr);
          freeUsize(outLenPtr);
          exports.ghostty_formatter_free(formatterPtr);
        }
      } finally {
        freeOpaque(formatterPtrPtr);
        freeBytes(optsPtr, optsSize);
      }
    },
    buildInfoBool(kind) {
      const ptr = allocBytes(1);
      try {
        const result = exports.ghostty_build_info(kind, ptr);
        if (result !== 0) return false;
        return new Uint8Array(memory.buffer, ptr, 1)[0] !== 0;
      } finally {
        freeBytes(ptr, 1);
      }
    },
    buildInfoString(kind) {
      const size = structSize("GhosttyString");
      const ptr = allocBytes(size);
      try {
        new Uint8Array(memory.buffer, ptr, size).fill(0);
        const result = exports.ghostty_build_info(kind, ptr);
        if (result !== 0) return "";
        return readGhosttyString(ptr);
      } finally {
        freeBytes(ptr, size);
      }
    },
  };

  return runtime;
}

function createStringHandle(value) {
  return {
    value: String(value ?? ""),
    index: 0,
  };
}

function createBridgeModule() {
  return {
    begin_create_string() {
      return { chars: [] };
    },
    string_append_char(handle, ch) {
      handle.chars.push(String.fromCharCode(ch & 0xffff));
    },
    finish_create_string(handle) {
      return handle.chars.join("");
    },
    begin_read_string(value) {
      return createStringHandle(value);
    },
    string_read_char(handle) {
      if (handle.index >= handle.value.length) {
        return -1;
      }
      const codeUnit = handle.value.charCodeAt(handle.index);
      handle.index += 1;
      return codeUnit;
    },
    finish_read_string(_handle) {
    },
    begin_create_byte_array() {
      return [];
    },
    byte_array_append_byte(handle, ch) {
      handle.push(ch & 0xff);
    },
    finish_create_byte_array(handle) {
      return Uint8Array.from(handle);
    },
  };
}

export async function createGhosttyHostHarness({ wasmPath }) {
  const runtime = await loadGhosttyRuntime(wasmPath);
  const bridge = createBridgeModule();
  const state = {
    loaded: true,
    lastError: "",
  };

  const ghosttyHost = {
    load(requestedPath) {
      state.lastError = "";
      if (requestedPath && String(requestedPath).length > 0) {
        runtime.requestedPath = String(requestedPath);
      }
      state.loaded = true;
      return true;
    },
    loaded() {
      return state.loaded;
    },
    last_error() {
      return state.lastError;
    },
    terminal_new(cols, rows, maxScrollback) {
      const terminal = runtime.createTerminal(cols, rows, maxScrollback);
      if (terminal === null) {
        state.lastError = "ghostty_terminal_new failed";
      }
      return terminal;
    },
    terminal_is_null(terminal) {
      return terminal == null;
    },
    terminal_close(terminal) {
      runtime.closeTerminal(terminal);
    },
    terminal_write(terminal, value) {
      runtime.writeTerminal(terminal, value);
    },
    terminal_reset(terminal) {
      runtime.resetTerminal(terminal);
    },
    terminal_resize(terminal, cols, rows, cellWidthPx, cellHeightPx) {
      return runtime.resizeTerminal(
        terminal,
        cols,
        rows,
        cellWidthPx,
        cellHeightPx,
      );
    },
    terminal_cols(terminal) {
      return runtime.terminalCols(terminal);
    },
    terminal_rows(terminal) {
      return runtime.terminalRows(terminal);
    },
    terminal_title(terminal) {
      return runtime.terminalTitle(terminal);
    },
    terminal_pwd(terminal) {
      return runtime.terminalPwd(terminal);
    },
    terminal_format(terminal, format, trim, unwrap) {
      return runtime.formatTerminal(terminal, format, trim, unwrap);
    },
    build_info_bool(field) {
      return runtime.buildInfoBool(field);
    },
    build_info_string(field) {
      return runtime.buildInfoString(field);
    },
  };

  return {
    runtime,
    ghostty_bridge: bridge,
    __moonbit_fs_unstable: {
      begin_read_string: bridge.begin_read_string,
      string_read_char: bridge.string_read_char,
      finish_read_string: bridge.finish_read_string,
    },
    ghostty_host: ghosttyHost,
  };
}
