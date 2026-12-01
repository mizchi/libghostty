///|
#external
priv type GhosttyStringCreateHandle

///|
#external
priv type GhosttyStringReadHandle

///|
#external
priv type GhosttyExternString

///|
fn begin_create_string() -> GhosttyStringCreateHandle = "ghostty_bridge" "begin_create_string"

///|
fn string_append_char(handle : GhosttyStringCreateHandle, ch : Char) -> Unit = "ghostty_bridge" "string_append_char"

///|
fn finish_create_string(
  handle : GhosttyStringCreateHandle,
) -> GhosttyExternString = "ghostty_bridge" "finish_create_string"

///|
fn string_to_extern(value : String) -> GhosttyExternString {
  let handle = begin_create_string()
  for i = 0; i < value.length(); i = i + 1 {
    string_append_char(handle, UInt16::unsafe_to_char(value.code_unit_at(i)))
  }
  finish_create_string(handle)
}

///|
fn begin_read_string(value : GhosttyExternString) -> GhosttyStringReadHandle = "ghostty_bridge" "begin_read_string"

///|
fn string_read_char(handle : GhosttyStringReadHandle) -> Int32 = "ghostty_bridge" "string_read_char"

///|
fn finish_read_string(handle : GhosttyStringReadHandle) -> Unit = "ghostty_bridge" "finish_read_string"

///|
fn string_from_extern(value : GhosttyExternString) -> String {
  let builder = StringBuilder::new()
  let handle = begin_read_string(value)
  while true {
    let ch = string_read_char(handle)
    if ch == -1 {
      break
    } else {
      builder.write_char(Int32::unsafe_to_char(ch))
    }
  }
  finish_read_string(handle)
  builder.to_string()
}

///|
#external
priv type GhosttyByteArrayCreateHandle

///|
#external
priv type GhosttyExternByteArray

///|
fn begin_create_byte_array() -> GhosttyByteArrayCreateHandle = "ghostty_bridge" "begin_create_byte_array"

///|
fn byte_array_append_byte(
  handle : GhosttyByteArrayCreateHandle,
  ch : Int32,
) -> Unit = "ghostty_bridge" "byte_array_append_byte"

///|
fn finish_create_byte_array(
  handle : GhosttyByteArrayCreateHandle,
) -> GhosttyExternByteArray = "ghostty_bridge" "finish_create_byte_array"

///|
fn byte_array_to_extern(value : Bytes) -> GhosttyExternByteArray {
  let handle = begin_create_byte_array()
  for i = 0; i < value.length(); i = i + 1 {
    byte_array_append_byte(handle, value[i].to_int())
  }
  finish_create_byte_array(handle)
}
