/// Preencha com os dados do seu projeto Supabase
/// (Project Settings -> API). A chave "anon" é pública por design;
/// quem protege os dados é o RLS criado em supabase/schema.sql.
class SupabaseConfig {
  static const String url = 'COLE_AQUI_A_PROJECT_URL';
  static const String anonKey = 'COLE_AQUI_A_ANON_KEY';

  /// Esquema de retorno do login no Android (deve bater com o AndroidManifest
  /// e com as "Redirect URLs" do Supabase).
  static const String redirectMobile = 'io.supabase.calculadora3d://login-callback/';

  static bool get configurado =>
      url.startsWith('https://') && !anonKey.startsWith('COLE_AQUI');
}
