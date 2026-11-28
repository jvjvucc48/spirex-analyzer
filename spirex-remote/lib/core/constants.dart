const String appName = 'Spirex';
const String appVersion = '2.1.0';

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

const List<String> supportedTimeframes = ['1h', '4h', '1d'];

const Duration networkTimeout = Duration(seconds: 15);

/// The client contains no billing or subscription integration.
const bool allFeaturesFree = true;

/// The watcher checks trades every 5 minutes while the app process is alive.
const Duration watchCheckInterval = Duration(minutes: 5);

/// Yahoo Finance chart endpoint (confirmed from the real bundle).
const String yahooFinanceBaseUrl = 'https://query1.finance.yahoo.com/v8/finance/chart';

/// The analyzer and voice output use on-device Android capabilities only.
const String localEngineLabel = 'SPIREX Local';
