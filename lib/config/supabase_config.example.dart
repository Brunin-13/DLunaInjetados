// Exemplo de configuração do Supabase.
// O arquivo real é lib/config/supabase_config.dart, versionado no repositório.
// A chave usada é a "publishable" (pública), protegida pelas políticas RLS.
// Supabase Dashboard > Project Settings > API

import 'package:supabase_flutter/supabase_flutter.dart';

const String supabaseUrl = 'https://SEU_PROJETO.supabase.co';
const String supabaseAnonKey = 'SUA_PUBLISHABLE_KEY_AQUI';

final SupabaseClient supabase = SupabaseClient(supabaseUrl, supabaseAnonKey);
