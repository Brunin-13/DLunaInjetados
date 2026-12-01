// Exemplo de configuração do Supabase.
// Copie este arquivo para supabase_config.dart e preencha com os valores reais do seu projeto.
// Supabase Dashboard > Project Settings > API

import 'package:supabase_flutter/supabase_flutter.dart';

const String supabaseUrl = 'https://SEU_PROJETO.supabase.co';
const String supabaseAnonKey = 'SUA_ANON_KEY_AQUI';

final SupabaseClient supabase = SupabaseClient(supabaseUrl, supabaseAnonKey);
