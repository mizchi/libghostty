///|
fn native_test_config() -> RuntimeConfig {
  {
    native_library_path: Some(
      @env.get_env_var("LIBGHOSTTY_VT_TEST_LIBRARY").unwrap_or(
        "./vendor/libghostty-vt.dylib",
      ),
    ),
    wasm_module_path: Some("./.runtime/ghostty-vt.wasm"),
  }
}

///|
async test "native: load and format plain text through the shared API" {
  configure(native_test_config())
  assert_true(load())
  let terminal = Terminal::new(options=TerminalOptions::{
    cols: 20,
    rows: 6,
    max_scrollback: 0,
  }).unwrap()
  terminal.write("Hello, World!\r\n")
  terminal.write("\u001b[1;32mGreen Text\u001b[0m\r\n")
  terminal.write("\u001b]0;sample-title\u0007")
  assert_eq(terminal.cols(), 20)
  assert_eq(terminal.rows(), 6)
  assert_eq(terminal.title(), Some("sample-title"))
  let rendered = terminal.format_plain()
  assert_eq(rendered, "Hello, World!\nGreen Text")
  terminal.close()
}
