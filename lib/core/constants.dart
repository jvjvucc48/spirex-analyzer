const String appName = 'Spirex Analyzer';
const String supabaseProjectUrl = 'https://fasvgpijkvvpmwrzesiy.supabase.co';
const String aiEndpoint = '$supabaseProjectUrl/functions/v1/spirex-ai';
const String ttsEndpoint = '$supabaseProjectUrl/functions/v1/tts';
// Supabase anon keys are public client identifiers; never place service-role secrets in an app.
const String supabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZhc3ZncGlqa3Z2cG13cnplc2l5Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjQ2ODM4NzMsImV4cCI6MjA4MDI1OTg3M30.YxYyhn_mxiJDXwy8fNNOhIhHz52pDa5VM57MB3psi0I';
const List<String> supportedSymbols = [
  'BTCUSDT',
  'ETHUSDT',
  'SOLUSDT',
  'BNBUSDT',
  'XRPUSDT',
  'DOGEUSDT',
  'ADAUSDT',
  'AVAXUSDT',
  'LINKUSDT',
  'TONUSDT',
  'GOLD'
];
const List<String> supportedTimeframes = ['1h', '4h', '1d'];
const Duration networkTimeout = Duration(seconds: 15);
