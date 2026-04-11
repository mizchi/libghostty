///|
fn utf8_bytes_to_string(value : Bytes) -> String {
  let builder = StringBuilder::new()
  @encoding.decode_to(value[:], builder, encoding=UTF8) catch {
    _ => ()
  }
  builder.to_string()
}
