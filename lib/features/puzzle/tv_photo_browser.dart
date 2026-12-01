import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/tv/tv_photos.dart';
import '../../core/tv/tv_tappable.dart';
import '../../core/ui/kid_text.dart';
import '../../core/ui/palette.dart';
import '../../domain/models/app_language.dart';
import '../../domain/models/ui_text.dart';
import '../common/page_header.dart';

/// The TV's pictures in a grid to move through with the remote; OK picks one for the puzzle.
/// Returns the picture's bytes, or null when the child goes back.
class TvPhotoBrowser extends StatefulWidget {
  const TvPhotoBrowser({super.key});

  @override
  State<TvPhotoBrowser> createState() => _TvPhotoBrowserState();
}

enum _Stage { loading, needsPermission, empty, photos }

class _TvPhotoBrowserState extends State<TvPhotoBrowser> {
  _Stage _stage = _Stage.loading;
  List<int> _ids = const [];
  final Map<int, Future<Uint8List?>> _thumbs = {};
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _load(ask: false);
  }

  Future<void> _load({required bool ask}) async {
    setState(() => _stage = _Stage.loading);
    var allowed = await TvPhotos.hasPermission();
    if (!allowed && ask) allowed = await TvPhotos.requestPermission();
    if (!mounted) return;
    if (!allowed) {
      setState(() => _stage = _Stage.needsPermission);
      return;
    }
    final ids = await TvPhotos.list();
    if (!mounted) return;
    setState(() {
      _ids = ids;
      _stage = ids.isEmpty ? _Stage.empty : _Stage.photos;
    });
  }

  Future<void> _open(int id) async {
    if (_opening) return;
    setState(() => _opening = true);
    final bytes = await TvPhotos.read(id);
    if (!mounted) return;
    setState(() => _opening = false);
    if (bytes != null) Navigator.of(context).pop(bytes);
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [rgb(1, 0.45, 0.55), rgb(1, 0.65, 0.2)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: SafeArea(
          child: Column(children: [
            PageHeader(title: UIText.choosePhoto.resolve(language), onBack: () => Navigator.of(context).pop()),
            Expanded(child: _body(language)),
          ]),
        ),
      ),
    );
  }

  Widget _body(AppLanguage language) {
    switch (_stage) {
      case _Stage.loading:
        return const Center(child: CircularProgressIndicator(color: Colors.white));
      case _Stage.needsPermission:
        return _message('🖼️', UIText.tvPhotosAsk.resolve(language), UIText.tvPhotosAllow.resolve(language), () => _load(ask: true));
      case _Stage.empty:
        return _message('📂', UIText.tvPhotosNone.resolve(language), UIText.tryAgain.resolve(language), () => _load(ask: false));
      case _Stage.photos:
        return Stack(children: [
          GridView.builder(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 220, mainAxisSpacing: 16, crossAxisSpacing: 16),
            itemCount: _ids.length,
            itemBuilder: (context, i) {
              final id = _ids[i];
              final thumb = _thumbs[id] ??= TvPhotos.thumbnail(id);
              return TvTappable(
                autofocus: i == 0,
                radius: 16,
                onTap: () => _open(id),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: ColoredBox(
                    color: Colors.white.withValues(alpha: 0.25),
                    child: FutureBuilder<Uint8List?>(
                      future: thumb,
                      builder: (context, snap) => snap.data == null
                          ? const SizedBox.expand()
                          : Image.memory(snap.data!, fit: BoxFit.cover, gaplessPlayback: true, width: double.infinity, height: double.infinity),
                    ),
                  ),
                ),
              );
            },
          ),
          if (_opening) const Center(child: CircularProgressIndicator(color: Colors.white)),
        ]);
    }
  }

  Widget _message(String icon, String text, String button, VoidCallback onPressed) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(icon, style: const TextStyle(fontSize: 64)),
            const SizedBox(height: 16),
            Text(text, textAlign: TextAlign.center, style: kid(20, color: Colors.white, shadows: softTextShadow)),
            const SizedBox(height: 24),
            TvTappable(
              autofocus: true,
              radius: 30,
              onTap: onPressed,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30)),
                child: Text(button, style: kid(18, color: rgb(0.85, 0.3, 0.35))),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
