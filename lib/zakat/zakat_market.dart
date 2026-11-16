import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../qoout_prefs.dart';
import 'zakat_models.dart';

typedef MarketJsonFetcher = Future<Map<String, dynamic>> Function(Uri uri);

class MetalSpot {
  const MetalSpot(this.usdPerOunce, this.updatedAt, this.source);
  final double usdPerOunce;
  final DateTime updatedAt;
  final String source;
  Map<String, Object> toJson() => {
        'price': usdPerOunce,
        'at': updatedAt.toIso8601String(),
        'source': source
      };
  factory MetalSpot.fromJson(Map<String, dynamic> json) {
    final price = (json['price'] as num).toDouble();
    if (!price.isFinite || price <= 0) {
      throw const FormatException('Invalid metal price');
    }
    return MetalSpot(price, DateTime.parse(json['at'] as String).toUtc(),
        json['source'] as String);
  }
}

class ZakatMarketSnapshot {
  const ZakatMarketSnapshot(
      {this.gold,
      this.silver,
      this.rates = const {},
      this.fxDate,
      this.fetchedAt});
  final MetalSpot? gold, silver;
  final Map<String, double> rates;
  final DateTime? fxDate, fetchedAt;
  double? rate(String currency) =>
      currency == 'USD' ? 1 : rates[currency.toLowerCase()];
  double? gramPrice(String currency, {required bool goldMetal}) {
    final metal = goldMetal ? gold : silver, fx = rate(currency);
    if (metal == null || fx == null || fx <= 0) return null;
    final value = metal.usdPerOunce / troyOunceGrams * fx;
    return value.isFinite && value > 0 ? value : null;
  }

  double? conversion(String from, String to) {
    final a = rate(from), b = rate(to);
    if (a == null || b == null || a <= 0) return null;
    final value = b / a;
    return value.isFinite && value > 0 ? value : null;
  }

  bool get complete =>
      gold != null && silver != null && rates.isNotEmpty && fxDate != null;
  Map<String, Object?> toJson() => {
        'gold': gold?.toJson(),
        'silver': silver?.toJson(),
        'rates': rates,
        'fxDate': fxDate?.toIso8601String(),
        'fetchedAt': fetchedAt?.toIso8601String()
      };
  factory ZakatMarketSnapshot.fromJson(Map<String, dynamic> json) {
    final rates = <String, double>{};
    for (final entry in ((json['rates'] as Map?) ?? {}).entries) {
      final n = entry.value;
      if (n is num && n.isFinite && n > 0) {
        rates[entry.key.toString().toLowerCase()] = n.toDouble();
      }
    }
    return ZakatMarketSnapshot(
        gold: json['gold'] == null
            ? null
            : MetalSpot.fromJson(
                Map<String, dynamic>.from(json['gold'] as Map)),
        silver: json['silver'] == null
            ? null
            : MetalSpot.fromJson(
                Map<String, dynamic>.from(json['silver'] as Map)),
        rates: rates,
        fxDate: DateTime.tryParse(json['fxDate']?.toString() ?? '')?.toUtc(),
        fetchedAt:
            DateTime.tryParse(json['fetchedAt']?.toString() ?? '')?.toUtc());
  }
}

class ZakatMarketRefresh {
  const ZakatMarketRefresh(this.snapshot,
      {this.usedCache = false, this.failed = false});
  final ZakatMarketSnapshot snapshot;
  final bool usedCache, failed;
}

class ZakatMarketService {
  ZakatMarketService({MarketJsonFetcher? fetchJson})
      : _fetchJson = fetchJson ?? _httpJson;
  static final shared = ZakatMarketService();
  static const cacheKey = 'qoout_zakat_market_v1';
  final MarketJsonFetcher _fetchJson;
  Future<ZakatMarketRefresh>? _pending;

  Future<ZakatMarketSnapshot?> loadCached() async {
    try {
      final text = (await QoootPrefs.instance()).getString(cacheKey);
      return text == null
          ? null
          : ZakatMarketSnapshot.fromJson(
              jsonDecode(text) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<ZakatMarketRefresh> refresh({bool force = false}) {
    final pending = _pending;
    if (pending != null) return pending;
    final future = _refresh(force: force);
    _pending = future;
    return future.whenComplete(() => _pending = null);
  }

  Future<ZakatMarketRefresh> _refresh({required bool force}) async {
    final cached = await loadCached() ?? const ZakatMarketSnapshot();
    final age = cached.fetchedAt == null
        ? null
        : DateTime.now().toUtc().difference(cached.fetchedAt!);
    // Respect provider caching (>=30 seconds), even for repeated manual taps.
    if (cached.complete &&
        age != null &&
        !age.isNegative &&
        age <
            (force
                ? const Duration(seconds: 30)
                : const Duration(minutes: 15))) {
      return ZakatMarketRefresh(cached, usedCache: true);
    }
    Future<MetalSpot?> metal(String symbol) async {
      try {
        final json = await _fetchJson(
            Uri.parse('https://api.gold-api.com/price/$symbol'));
        if (json['symbol'] != symbol ||
            (json['currency'] != null && json['currency'] != 'USD')) {
          throw const FormatException('Wrong quoted asset/currency');
        }
        final price = (json['price'] as num).toDouble();
        if (!price.isFinite || price <= 0) {
          throw const FormatException('Invalid spot price');
        }
        return MetalSpot(price,
            DateTime.parse(json['updatedAt'] as String).toUtc(), 'Gold API');
      } catch (_) {
        return null;
      }
    }

    Future<ZakatMarketSnapshot?> fx() async {
      for (final url in [
        'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.min.json',
        'https://latest.currency-api.pages.dev/v1/currencies/usd.min.json',
      ]) {
        try {
          final json = await _fetchJson(Uri.parse(url));
          final rates = <String, double>{};
          for (final entry in (json['usd'] as Map).entries) {
            final n = entry.value;
            if (n is num && n.isFinite && n > 0) {
              rates[entry.key.toString().toLowerCase()] = n.toDouble();
            }
          }
          if (rates['usd'] == null || (rates['usd']! - 1).abs() > .00001) {
            throw const FormatException('Wrong FX base');
          }
          return ZakatMarketSnapshot(
              rates: rates,
              fxDate: DateTime.parse('${json['date']}T00:00:00Z'));
        } catch (_) {/* Try the documented independent CDN. */}
      }
      return null;
    }

    final values =
        await Future.wait<Object?>([metal('XAU'), metal('XAG'), fx()]);
    final table = values[2] as ZakatMarketSnapshot?;
    MetalSpot? gold = values[0] as MetalSpot?, silver = values[1] as MetalSpot?;
    // A daily metal quote is a useful documented fallback, never a fabricated
    // current price. USD->XAU/XAG expresses ounces per dollar, so invert it.
    MetalSpot? daily(String symbol) {
      final price = table?.rates[symbol];
      if (price == null || table?.fxDate == null) return null;
      if (!(1 / price).isFinite) return null;
      return MetalSpot(1 / price, table!.fxDate!, 'Currency API · daily');
    }

    gold ??= daily('xau');
    silver ??= daily('xag');
    final failed = gold == null || silver == null || table == null;
    final result = ZakatMarketSnapshot(
        gold: gold ?? cached.gold,
        silver: silver ?? cached.silver,
        rates: table?.rates ?? cached.rates,
        fxDate: table?.fxDate ?? cached.fxDate,
        fetchedAt: failed ? cached.fetchedAt : DateTime.now().toUtc());
    try {
      await (await QoootPrefs.instance())
          .setString(cacheKey, jsonEncode(result.toJson()));
    } catch (_) {/* Offline calculator still works. */}
    return ZakatMarketRefresh(result, usedCache: failed, failed: failed);
  }

  static Future<Map<String, dynamic>> _httpJson(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request =
          await client.getUrl(uri).timeout(const Duration(seconds: 10));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response =
          await request.close().timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw HttpException('Price service ${response.statusCode}');
      }
      var count = 0;
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 10))) {
        count += chunk.length;
        if (count > 1024 * 1024) {
          throw const FormatException('Oversized quote response');
        }
        bytes.addAll(chunk);
      }
      return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    } finally {
      client.close(force: true);
    }
  }
}
