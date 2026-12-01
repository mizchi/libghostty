///|
#external
type BackendTerminal

///|
#external
priv type JsPromise[T]

///|
fn[T, U] JsPromise::cast(self : JsPromise[T]) -> @js_async.Promise[U] = "%identity"

///|
extern "js" fn js_backend_load_ffi(
  wasm_module_path : String,
) -> JsPromise[Bool] =
  #| async (configuredPath) => {
  #|   const g = globalThis;
  #|   if (g.__mbt_ghostty_runtime) {
  #|     return true;
  #|   }
  #|   try {
  #|     const source =
  #|       configuredPath ||
  #|       g.__mbt_ghostty_wasm_module_path ||
  #|       g.LIBGHOSTTY_WASM_PATH ||
  #|       g.LIBGHOSTTY_WASM_URL ||
  #|       "./vendor/ghostty-vt.wasm";
  #|     g.__mbt_ghostty_wasm_module_path = source;
  #|     const readBytes = async (pathOrUrl) => {
  #|       if (typeof process !== "undefined" && process.versions?.node) {
  #|         if (/^https?:\/\//.test(pathOrUrl)) {
  #|           const response = await fetch(pathOrUrl);
  #|           if (!response.ok) {
  #|             throw new Error(`failed to fetch ${pathOrUrl}: ${response.status}`);
  #|           }
  #|           return new Uint8Array(await response.arrayBuffer());
  #|         }
  #|         const fs = await import("node:fs/promises");
  #|         return new Uint8Array(await fs.readFile(pathOrUrl));
  #|       }
  #|       const response = await fetch(pathOrUrl);
  #|       if (!response.ok) {
  #|         throw new Error(`failed to fetch ${pathOrUrl}: ${response.status}`);
  #|       }
  #|       return new Uint8Array(await response.arrayBuffer());
  #|     };
  #|     const wasmBytes = await readBytes(source);
  #|     let runtime = null;
  #|     const imports = {
  #|       env: {
  #|         log: (ptr, len) => {
  #|           if (!runtime || !runtime.memory || !ptr || !len) return;
  #|           const text = runtime.decoder.decode(
  #|             new Uint8Array(runtime.memory.buffer, ptr, len),
  #|           );
  #|           console.debug(`[ghostty.wasm] ${text}`);
  #|         },
  #|       },
  #|     };
  #|     const { instance } = await WebAssembly.instantiate(wasmBytes, imports);
  #|     const exports = instance.exports;
  #|     const memory = exports.memory;
  #|     if (!memory) {
  #|       throw new Error("ghostty runtime is missing exported memory");
  #|     }
  #|     const encoder = new TextEncoder();
  #|     const decoder = new TextDecoder();
  #|     const readCString = (ptr) => {
  #|       const bytes = new Uint8Array(memory.buffer);
  #|       let end = ptr >>> 0;
  #|       while (end < bytes.length && bytes[end] !== 0) {
  #|         end += 1;
  #|       }
  #|       return decoder.decode(bytes.subarray(ptr, end));
  #|     };
  #|     const typeJsonPtr = exports.ghostty_type_json();
  #|     const typeLayout = JSON.parse(readCString(typeJsonPtr));
  #|     const fieldInfo = (structName, fieldName) => {
  #|       const struct = typeLayout[structName];
  #|       if (!struct || !struct.fields || !struct.fields[fieldName]) {
  #|         throw new Error(`missing ABI layout for ${structName}.${fieldName}`);
  #|       }
  #|       return struct.fields[fieldName];
  #|     };
  #|     const structSize = (structName) => {
  #|       const struct = typeLayout[structName];
  #|       if (!struct || !struct.size) {
  #|         throw new Error(`missing ABI layout for ${structName}`);
  #|       }
  #|       return struct.size >>> 0;
  #|     };
  #|     const makeView = (ptr, len) => new DataView(memory.buffer, ptr, len);
  #|     const readRaw = (view, type, offset, size) => {
  #|       switch (type) {
  #|         case "u8":
  #|         case "bool":
  #|           return view.getUint8(offset);
  #|         case "u16":
  #|           return view.getUint16(offset, true);
  #|         case "i32":
  #|           return view.getInt32(offset, true);
  #|         case "u32":
  #|         case "enum":
  #|           return view.getUint32(offset, true);
  #|         case "u64":
  #|         case "usize":
  #|         case "ptr":
  #|         case "pointer":
  #|         case "opaque":
  #|           return size === 8
  #|             ? Number(view.getBigUint64(offset, true))
  #|             : view.getUint32(offset, true);
  #|         default:
  #|           throw new Error(`unsupported ABI field type ${type}`);
  #|       }
  #|     };
  #|     const writeRaw = (view, type, offset, size, value) => {
  #|       switch (type) {
  #|         case "u8":
  #|         case "bool":
  #|           view.setUint8(offset, value ? 1 : 0);
  #|           return;
  #|         case "u16":
  #|           view.setUint16(offset, value, true);
  #|           return;
  #|         case "i32":
  #|           view.setInt32(offset, value, true);
  #|           return;
  #|         case "u32":
  #|         case "enum":
  #|           view.setUint32(offset, value >>> 0, true);
  #|           return;
  #|         case "u64":
  #|         case "usize":
  #|         case "ptr":
  #|         case "pointer":
  #|         case "opaque":
  #|           if (size === 8) {
  #|             view.setBigUint64(offset, BigInt(value), true);
  #|           } else {
  #|             view.setUint32(offset, value >>> 0, true);
  #|           }
  #|           return;
  #|         default:
  #|           throw new Error(`unsupported ABI field type ${type}`);
  #|       }
  #|     };
  #|     const readField = (view, structName, fieldName, baseOffset = 0) => {
  #|       const field = fieldInfo(structName, fieldName);
  #|       return readRaw(view, field.type, baseOffset + field.offset, field.size);
  #|     };
  #|     const writeField = (view, structName, fieldName, value, baseOffset = 0) => {
  #|       const field = fieldInfo(structName, fieldName);
  #|       writeRaw(view, field.type, baseOffset + field.offset, field.size, value);
  #|     };
  #|     const allocBytes = (len) => exports.ghostty_wasm_alloc_u8_array(len >>> 0) >>> 0;
  #|     const freeBytes = (ptr, len) => {
  #|       if (ptr) exports.ghostty_wasm_free_u8_array(ptr >>> 0, len >>> 0);
  #|     };
  #|     const allocOpaque = () => exports.ghostty_wasm_alloc_opaque() >>> 0;
  #|     const freeOpaque = (ptr) => {
  #|       if (ptr) exports.ghostty_wasm_free_opaque(ptr >>> 0);
  #|     };
  #|     const allocUsize = () => exports.ghostty_wasm_alloc_usize() >>> 0;
  #|     const freeUsize = (ptr) => {
  #|       if (ptr) exports.ghostty_wasm_free_usize(ptr >>> 0);
  #|     };
  #|     const readPointer = (ptr) => {
  #|       const view = makeView(ptr >>> 0, 4);
  #|       return view.getUint32(0, true) >>> 0;
  #|     };
  #|     const readUsize = (ptr) => {
  #|       const view = makeView(ptr >>> 0, 4);
  #|       return view.getUint32(0, true) >>> 0;
  #|     };
  #|     const readGhosttyString = (ptr) => {
  #|       const size = structSize("GhosttyString");
  #|       const view = makeView(ptr >>> 0, size);
  #|       const dataPtr = readField(view, "GhosttyString", "ptr");
  #|       const dataLen = readField(view, "GhosttyString", "len");
  #|       if (!dataPtr || !dataLen) return "";
  #|       return decoder.decode(new Uint8Array(memory.buffer, dataPtr, dataLen));
  #|     };
  #|     const writeBuffer = (bytes) => {
  #|       const ptr = allocBytes(bytes.length);
  #|       new Uint8Array(memory.buffer).set(bytes, ptr);
  #|       return ptr;
  #|     };
  #|     const withTerminalString = (terminal, dataKind) => {
  #|       const size = structSize("GhosttyString");
  #|       const ptr = allocBytes(size);
  #|       try {
  #|         new Uint8Array(memory.buffer, ptr, size).fill(0);
  #|         const result = exports.ghostty_terminal_get(terminal.termPtr, dataKind, ptr);
  #|         if (result !== 0) return "";
  #|         return readGhosttyString(ptr);
  #|       } finally {
  #|         freeBytes(ptr, size);
  #|       }
  #|     };
  #|     const withTerminalU16 = (terminal, dataKind) => {
  #|       const ptr = allocBytes(2);
  #|       try {
  #|         const result = exports.ghostty_terminal_get(terminal.termPtr, dataKind, ptr);
  #|         if (result !== 0) return 0;
  #|         return makeView(ptr, 2).getUint16(0, true);
  #|       } finally {
  #|         freeBytes(ptr, 2);
  #|       }
  #|     };
  #|     runtime = {
  #|       exports,
  #|       memory,
  #|       encoder,
  #|       decoder,
  #|       createTerminal(cols, rows, maxScrollback) {
  #|         const optsSize = structSize("GhosttyTerminalOptions");
  #|         const optsPtr = allocBytes(optsSize);
  #|         new Uint8Array(memory.buffer, optsPtr, optsSize).fill(0);
  #|         const optsView = makeView(optsPtr, optsSize);
  #|         writeField(optsView, "GhosttyTerminalOptions", "cols", cols);
  #|         writeField(optsView, "GhosttyTerminalOptions", "rows", rows);
  #|         writeField(optsView, "GhosttyTerminalOptions", "max_scrollback", maxScrollback);
  #|         const outPtr = allocOpaque();
  #|         try {
  #|           const result = exports.ghostty_terminal_new(0, outPtr, optsPtr);
  #|           if (result !== 0) return null;
  #|           return { runtime, termPtr: readPointer(outPtr) };
  #|         } finally {
  #|           freeOpaque(outPtr);
  #|           freeBytes(optsPtr, optsSize);
  #|         }
  #|       },
  #|       closeTerminal(terminal) {
  #|         exports.ghostty_terminal_free(terminal.termPtr);
  #|       },
  #|       writeTerminal(terminal, value) {
  #|         const ptr = writeBuffer(value);
  #|         try {
  #|           exports.ghostty_terminal_vt_write(terminal.termPtr, ptr, value.length);
  #|         } finally {
  #|           freeBytes(ptr, value.length);
  #|         }
  #|       },
  #|       resetTerminal(terminal) {
  #|         exports.ghostty_terminal_reset(terminal.termPtr);
  #|       },
  #|       resizeTerminal(terminal, cols, rows, cellWidthPx, cellHeightPx) {
  #|         return exports.ghostty_terminal_resize(
  #|           terminal.termPtr,
  #|           cols,
  #|           rows,
  #|           cellWidthPx,
  #|           cellHeightPx,
  #|         ) === 0;
  #|       },
  #|       terminalCols(terminal) {
  #|         return withTerminalU16(terminal, 1);
  #|       },
  #|       terminalRows(terminal) {
  #|         return withTerminalU16(terminal, 2);
  #|       },
  #|       terminalTitle(terminal) {
  #|         return withTerminalString(terminal, 12);
  #|       },
  #|       terminalPwd(terminal) {
  #|         return withTerminalString(terminal, 13);
  #|       },
  #|       formatTerminal(terminal, emit, trim, unwrap) {
  #|         const optsSize = structSize("GhosttyFormatterTerminalOptions");
  #|         const optsPtr = allocBytes(optsSize);
  #|         new Uint8Array(memory.buffer, optsPtr, optsSize).fill(0);
  #|         const view = makeView(optsPtr, optsSize);
  #|         writeField(view, "GhosttyFormatterTerminalOptions", "size", optsSize);
  #|         writeField(view, "GhosttyFormatterTerminalOptions", "emit", emit);
  #|         writeField(view, "GhosttyFormatterTerminalOptions", "unwrap", unwrap);
  #|         writeField(view, "GhosttyFormatterTerminalOptions", "trim", trim);
  #|         const extraOffset = fieldInfo("GhosttyFormatterTerminalOptions", "extra").offset;
  #|         const extraSize = structSize("GhosttyFormatterTerminalExtra");
  #|         writeField(view, "GhosttyFormatterTerminalExtra", "size", extraSize, extraOffset);
  #|         const screenOffset = fieldInfo("GhosttyFormatterTerminalExtra", "screen").offset;
  #|         const screenSize = structSize("GhosttyFormatterScreenExtra");
  #|         writeField(
  #|           view,
  #|           "GhosttyFormatterScreenExtra",
  #|           "size",
  #|           screenSize,
  #|           extraOffset + screenOffset,
  #|         );
  #|         const formatterPtrPtr = allocOpaque();
  #|         try {
  #|           const created = exports.ghostty_formatter_terminal_new(
  #|             0,
  #|             formatterPtrPtr,
  #|             terminal.termPtr,
  #|             optsPtr,
  #|           );
  #|           if (created !== 0) {
  #|             return "";
  #|           }
  #|           const formatterPtr = readPointer(formatterPtrPtr);
  #|           const outPtrPtr = allocOpaque();
  #|           const outLenPtr = allocUsize();
  #|           try {
  #|             const formatted = exports.ghostty_formatter_format_alloc(
  #|               formatterPtr,
  #|               0,
  #|               outPtrPtr,
  #|               outLenPtr,
  #|             );
  #|             if (formatted !== 0) {
  #|               return "";
  #|             }
  #|             const outPtr = readPointer(outPtrPtr);
  #|             const outLen = readUsize(outLenPtr);
  #|             const text = decoder.decode(new Uint8Array(memory.buffer, outPtr, outLen));
  #|             exports.ghostty_free(0, outPtr, outLen);
  #|             return text;
  #|           } finally {
  #|             freeOpaque(outPtrPtr);
  #|             freeUsize(outLenPtr);
  #|             exports.ghostty_formatter_free(formatterPtr);
  #|           }
  #|         } finally {
  #|           freeOpaque(formatterPtrPtr);
  #|           freeBytes(optsPtr, optsSize);
  #|         }
  #|       },
  #|       buildInfoBool(kind) {
  #|         const ptr = allocBytes(1);
  #|         try {
  #|           const result = exports.ghostty_build_info(kind, ptr);
  #|           if (result !== 0) return false;
  #|           return new Uint8Array(memory.buffer, ptr, 1)[0] !== 0;
  #|         } finally {
  #|           freeBytes(ptr, 1);
  #|         }
  #|       },
  #|       buildInfoString(kind) {
  #|         const size = structSize("GhosttyString");
  #|         const ptr = allocBytes(size);
  #|         try {
  #|           new Uint8Array(memory.buffer, ptr, size).fill(0);
  #|           const result = exports.ghostty_build_info(kind, ptr);
  #|           if (result !== 0) return "";
  #|           return readGhosttyString(ptr);
  #|         } finally {
  #|           freeBytes(ptr, size);
  #|         }
  #|       },
  #|     };
  #|     g.__mbt_ghostty_runtime = runtime;
  #|     g.__mbt_ghostty_last_error = "";
  #|     return true;
  #|   } catch (error) {
  #|     g.__mbt_ghostty_last_error = error?.stack || String(error);
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_backend_loaded_ffi() -> Bool =
  #| () => !!globalThis.__mbt_ghostty_runtime

///|
extern "js" fn js_backend_last_error_ffi() -> String =
  #| () => globalThis.__mbt_ghostty_last_error || ""

///|
extern "js" fn js_backend_new_ffi(
  cols : Int32,
  rows : Int32,
  max_scrollback : Int32,
) -> BackendTerminal =
  #| (cols, rows, maxScrollback) => {
  #|   const runtime = globalThis.__mbt_ghostty_runtime;
  #|   if (!runtime) return null;
  #|   return runtime.createTerminal(cols, rows, maxScrollback);
  #| }

///|
#borrow(terminal)
extern "js" fn js_backend_terminal_is_null_ffi(
  terminal : BackendTerminal,
) -> Bool =
  #| (terminal) => terminal == null

///|
#borrow(terminal)
extern "js" fn js_backend_close_ffi(terminal : BackendTerminal) -> Unit =
  #| (terminal) => terminal.runtime.closeTerminal(terminal)

///|
#borrow(terminal, value)
extern "js" fn js_backend_write_ffi(
  terminal : BackendTerminal,
  value : Bytes,
) -> Unit =
  #| (terminal, value) => terminal.runtime.writeTerminal(terminal, value)

///|
#borrow(terminal)
extern "js" fn js_backend_reset_ffi(terminal : BackendTerminal) -> Unit =
  #| (terminal) => terminal.runtime.resetTerminal(terminal)

///|
#borrow(terminal)
extern "js" fn js_backend_resize_ffi(
  terminal : BackendTerminal,
  cols : Int32,
  rows : Int32,
  cell_width_px : Int32,
  cell_height_px : Int32,
) -> Bool =
  #| (terminal, cols, rows, cellWidthPx, cellHeightPx) =>
  #|   terminal.runtime.resizeTerminal(
  #|     terminal,
  #|     cols,
  #|     rows,
  #|     cellWidthPx,
  #|     cellHeightPx,
  #|   )

///|
#borrow(terminal)
extern "js" fn js_backend_cols_ffi(terminal : BackendTerminal) -> Int32 =
  #| (terminal) => terminal.runtime.terminalCols(terminal)

///|
#borrow(terminal)
extern "js" fn js_backend_rows_ffi(terminal : BackendTerminal) -> Int32 =
  #| (terminal) => terminal.runtime.terminalRows(terminal)

///|
#borrow(terminal)
extern "js" fn js_backend_title_ffi(terminal : BackendTerminal) -> String =
  #| (terminal) => terminal.runtime.terminalTitle(terminal)

///|
#borrow(terminal)
extern "js" fn js_backend_pwd_ffi(terminal : BackendTerminal) -> String =
  #| (terminal) => terminal.runtime.terminalPwd(terminal)

///|
#borrow(terminal)
extern "js" fn js_backend_format_ffi(
  terminal : BackendTerminal,
  format : Int32,
  trim : Bool,
  unwrap : Bool,
) -> String =
  #| (terminal, format, trim, unwrap) =>
  #|   terminal.runtime.formatTerminal(terminal, format, trim, unwrap)

///|
extern "js" fn js_backend_build_info_bool_ffi(field : Int32) -> Bool =
  #| (field) => {
  #|   const runtime = globalThis.__mbt_ghostty_runtime;
  #|   return runtime ? runtime.buildInfoBool(field) : false;
  #| }

///|
extern "js" fn js_backend_build_info_string_ffi(field : Int32) -> String =
  #| (field) => {
  #|   const runtime = globalThis.__mbt_ghostty_runtime;
  #|   return runtime ? runtime.buildInfoString(field) : "";
  #| }

///|
async fn backend_load(config : RuntimeConfig) -> Bool {
  let wasm_module_path = match config.wasm_module_path {
    Some(path) => path
    None => ""
  }
  let promise = js_backend_load_ffi(wasm_module_path)
  @js_async.run_promise(fn(_signal) { promise.cast() })
}

///|
fn backend_loaded() -> Bool {
  js_backend_loaded_ffi()
}

///|
fn backend_name() -> String {
  "js-wasm"
}

///|
fn backend_last_error() -> String {
  js_backend_last_error_ffi()
}

///|
fn backend_build_info() -> BuildInfo? {
  if !backend_loaded() {
    return None
  }
  Some({
    simd: js_backend_build_info_bool_ffi(1),
    kitty_graphics: js_backend_build_info_bool_ffi(2),
    tmux_control_mode: js_backend_build_info_bool_ffi(3),
    version: js_backend_build_info_string_ffi(5),
  })
}

///|
fn backend_terminal_new(options : TerminalOptions) -> BackendTerminal? {
  if !backend_loaded() {
    return None
  }
  let terminal = js_backend_new_ffi(
    options.cols,
    options.rows,
    options.max_scrollback,
  )
  if js_backend_terminal_is_null_ffi(terminal) {
    None
  } else {
    Some(terminal)
  }
}

///|
fn backend_terminal_close(backend : BackendTerminal) -> Unit {
  js_backend_close_ffi(backend)
}

///|
fn backend_terminal_write(backend : BackendTerminal, value : Bytes) -> Unit {
  js_backend_write_ffi(backend, value)
}

///|
fn backend_terminal_reset(backend : BackendTerminal) -> Unit {
  js_backend_reset_ffi(backend)
}

///|
fn backend_terminal_resize(
  backend : BackendTerminal,
  cols : Int32,
  rows : Int32,
  cell_width_px : Int32,
  cell_height_px : Int32,
) -> Bool {
  js_backend_resize_ffi(backend, cols, rows, cell_width_px, cell_height_px)
}

///|
fn backend_terminal_cols(backend : BackendTerminal) -> Int32 {
  js_backend_cols_ffi(backend)
}

///|
fn backend_terminal_rows(backend : BackendTerminal) -> Int32 {
  js_backend_rows_ffi(backend)
}

///|
fn backend_terminal_title(backend : BackendTerminal) -> String {
  js_backend_title_ffi(backend)
}

///|
fn backend_terminal_pwd(backend : BackendTerminal) -> String {
  js_backend_pwd_ffi(backend)
}

///|
fn backend_terminal_format(
  backend : BackendTerminal,
  options : FormatOptions,
) -> String {
  let format = match options.format {
    Plain => 0
    Vt => 1
    Html => 2
  }
  js_backend_format_ffi(backend, format, options.trim, options.unwrap)
}
