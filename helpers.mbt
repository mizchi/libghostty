///|
fn string_to_utf8_bytes(value : String) -> Bytes {
  @encoding.encode(UTF8, value)
}

///|
fn empty_to_none(value : String) -> String? {
  if value == "" {
    None
  } else {
    Some(value)
  }
}
