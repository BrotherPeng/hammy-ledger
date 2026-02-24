class AppConfig {
  /// 接口基础地址
  /// 
  /// 优先通过 `--dart-define-from-file=.env.*` 读取编译时环境变量。
  /// 如果没有注入，则默认回退到本地调试地址。
  static const String apiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://127.0.0.1:3000',
  );
}
