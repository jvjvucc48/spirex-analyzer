const String appName = 'Spirex';
const String appVersion = '2.0.0';
const String supabaseProjectUrl = 'https://fasvgpijkvvpmwrzesiy.supabase.co';
const String aiEndpoint = '$supabaseProjectUrl/functions/v1/spirex-ai';
const String ttsEndpoint = '$supabaseProjectUrl/functions/v1/tts';
// Supabase anon keys are public client identifiers; never place service-role secrets in an app.
const String supabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZhc3ZncGlqa3Z2cG13cnplc2l5Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjQ2ODM4NzMsImV4cCI6MjA4MDI1OTg3M30.YxYyhn_mxiJDXwy8fNNOhIhHz52pDa5VM57MB3psi0I';

/// Binance crypto symbols (plus the GOLD pseudo-symbol).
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

/// Forex and indices via Yahoo Finance.
const List<String> supportedYahooSymbols = [
  'GBPUSD=X',
  'EURUSD=X',
  'USDJPY=X',
  'XAUUSD=X',
  '^GSPC',
  '^IXIC',
  '^DJI',
];

const List<String> supportedTimeframes = ['15m', '1h', '4h', '1d'];

const Duration networkTimeout = Duration(seconds: 15);

/// Free plan: 3 fast reads a day (gold, forex, indices and crypto).
const int freeFastReadsPerDay = 3;

/// The watcher checks watched trades every 5 minutes.
const Duration watchCheckInterval = Duration(minutes: 5);

/// Yahoo Finance chart endpoint (confirmed from the real bundle).
const String yahooFinanceBaseUrl = 'https://query1.finance.yahoo.com/v8/finance/chart';

/// Default AI model; overridable in Settings.
const String defaultAiModel = 'gpt-4o';
const List<String> supportedAiModels = [
  'gpt-4o', 'gpt-4o-mini', 'deepseek-chat', 'deepseek-reasoner'
];

/// TTS voices (OpenAI-compatible edge function).
const List<String> supportedVoices = ['alloy', 'echo', 'fable', 'onyx', 'nova', 'shimmer'];
