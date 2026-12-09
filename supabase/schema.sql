-- Rode este script UMA vez no Supabase: SQL Editor -> New query -> Run
create table if not exists public.dados (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  chave text not null,
  tipo text not null,          -- s=texto i=inteiro d=decimal b=booleano l=lista de textos x=apagado
  valor text,
  atualizado_em timestamptz not null default now(),
  primary key (user_id, chave)
);

alter table public.dados enable row level security;

create policy "dados_select_proprio" on public.dados
  for select using (auth.uid() = user_id);
create policy "dados_insert_proprio" on public.dados
  for insert with check (auth.uid() = user_id);
create policy "dados_update_proprio" on public.dados
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "dados_delete_proprio" on public.dados
  for delete using (auth.uid() = user_id);
