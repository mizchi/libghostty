///|
let runtime_config_storage : @ref.Ref[RuntimeConfig] = {
  val: RuntimeConfig::default(),
}

///|
pub fn configure(config : RuntimeConfig) -> Unit {
  runtime_config_storage.val = config
}

///|
fn runtime_config_current() -> RuntimeConfig {
  runtime_config_storage.val
}
