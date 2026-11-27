import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

/// Reads CoinDesk's public RSS feed and adds a lightweight headline sentiment.
class NewsService {
  NewsService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static final Uri _feedUri =
      Uri.parse('https://www.coindesk.com/arc/outboundfeeds/rss/');

  Future<List<Map<String, dynamic>>> fetchNews({int limit = 30}) async {
    try {
      final response = await _client.get(_feedUri, headers: const {
        'Accept': 'application/rss+xml, application/xml'
      }).timeout(const Duration(seconds: 25));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw NewsServiceException(
            'CoinDesk RSS returned HTTP ${response.statusCode}.');
      }
      final document = XmlDocument.parse(response.body);
      final items = document.findAllElements('item').take(limit.clamp(0, 100));
      return items.map((item) {
        final title = _text(item, 'title');
        final link = _text(item, 'link');
        return <String, dynamic>{
          'title': title,
          'link': link,
          'description': _text(item, 'description'),
          'publishedAt': _text(item, 'pubDate'),
          'sentiment': classifyHeadline(title),
        };
      }).toList(growable: false);
    } on NewsServiceException {
      rethrow;
    } catch (error) {
      throw NewsServiceException('Unable to load or parse CoinDesk news.',
          cause: error);
    }
  }

  /// Returns positive, negative, or neutral from headline keyword matches.
  String classifyHeadline(String headline) {
    final text = headline.toLowerCase();
    const positive = [
      'surge',
      'soar',
      'rally',
      'gain',
      'rise',
      'bull',
      'adoption',
      'approval',
      'ارتفاع',
      'صعود',
      'مكاسب',
      'انتعاش',
      'اعتماد',
      'موافقة',
      'إيجابي',
    ];
    const negative = [
      'crash',
      'plunge',
      'drop',
      'fall',
      'loss',
      'bear',
      'hack',
      'lawsuit',
      'ban',
      'سقوط',
      'هبوط',
      'خسائر',
      'اختراق',
      'حظر',
      'دعوى',
      'سلبي',
    ];
    final positives = positive.where(text.contains).length;
    final negatives = negative.where(text.contains).length;
    if (positives > negatives) return 'positive';
    if (negatives > positives) return 'negative';
    return 'neutral';
  }

  String _text(XmlElement parent, String name) =>
      parent.getElement(name)?.innerText.trim() ?? '';
}

class NewsServiceException implements Exception {
  const NewsServiceException(this.message, {this.cause});
  final String message;
  final Object? cause;

  @override
  String toString() =>
      'NewsServiceException: $message${cause == null ? '' : ' ($cause)'}';
}
