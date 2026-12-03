import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shows an asset image when present in the asset bundle, or [fallback]
/// without triggering HTTP 404 requests on missing placeholder paths.
class SmartImage extends StatefulWidget {
  final String asset;
  final Widget fallback;
  final BoxFit fit;

  const SmartImage({
    super.key,
    required this.asset,
    required this.fallback,
    this.fit = BoxFit.cover,
  });

  @override
  State<SmartImage> createState() => _SmartImageState();
}

class _SmartImageState extends State<SmartImage> {
  static Future<Set<String>?>? _manifestFuture;

  static Future<Set<String>?> _loadManifest() {
    return _manifestFuture ??= AssetManifest.loadFromAssetBundle(rootBundle)
        .then<Set<String>?>((manifest) => manifest.listAssets().toSet())
        .catchError((_) => null);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Set<String>?>(
      future: _loadManifest(),
      builder: (context, snapshot) {
        final assets = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done) {
          return widget.fallback;
        }
        if (assets != null && !assets.contains(widget.asset)) {
          return widget.fallback;
        }
        return Image.asset(
          widget.asset,
          fit: widget.fit,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, _, _) => widget.fallback,
        );
      },
    );
  }
}
