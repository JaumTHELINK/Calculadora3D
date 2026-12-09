# Configurar a sincronização (Supabase + login Google)

1. **Projeto**: supabase.com -> New project (plano Free).
2. **Tabela**: SQL Editor -> cole `supabase/schema.sql` -> Run.
3. **Chaves**: Project Settings -> API. Copie *Project URL* e *anon public key* para `lib/config/supabase_config.dart`.
4. **Google Cloud** (projeto calculadora3d-491902) -> APIs e serviços -> Credenciais -> Criar ID do cliente OAuth -> tipo **Aplicativo da Web**:
   - URI de redirecionamento autorizado: `https://SEU-PROJETO.supabase.co/auth/v1/callback`
   - Copie Client ID e Client secret.
   (Não usa SHA-1: o login abre o navegador, então o erro antigo "não foi possível conectar" não se aplica.)
5. **Supabase** -> Authentication -> Providers -> Google: ative e cole Client ID e Secret.
6. **Supabase** -> Authentication -> URL Configuration:
   - Redirect URLs: `io.supabase.calculadora3d://login-callback/` (celular) e a URL do site/`http://localhost:*` (web).
7. `flutter pub get`, depois `flutter run -d chrome` (web) e no celular por USB.
8. Em Configurações -> "Sincronização" -> Entrar com Google, nos dois aparelhos, com a mesma conta.
