-- Guarda o voto de cada usuário (1 = 👍, -1 = 👎) em cada anotação.
-- Assim a mesma pessoa alterna/remove o próprio voto em vez de somar vários.
ALTER TABLE public.observacoes
  ADD COLUMN IF NOT EXISTS votos_usuarios text NOT NULL DEFAULT '{}';
