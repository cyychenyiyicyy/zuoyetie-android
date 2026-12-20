import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// The optional server image is layered over the offline startup animation.
class ZuoyetieSplashOverlay extends StatefulWidget {
  const ZuoyetieSplashOverlay({
    super.key,
    required this.ready,
    required this.onFinished,
    this.imageUrl = '',
    this.logoAsset = 'assets/logo.png',
    this.authorAvatarAsset = 'assets/author_avatar.png',
    this.authorName = 'HidaTerm',
  });

  final bool ready;
  final VoidCallback onFinished;
  final String imageUrl;
  final String logoAsset;
  final String authorAvatarAsset;
  final String authorName;

  @override
  State<ZuoyetieSplashOverlay> createState() => _ZuoyetieSplashOverlayState();
}

class _ZuoyetieSplashOverlayState extends State<ZuoyetieSplashOverlay> {
  bool _logoVisible = false;
  bool _logoShifted = false;

  bool _showSpinner = false;
  bool _animationDone = false;
  bool _exiting = false;
  bool _started = false;
  final List<Timer> _timers = <Timer>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
      if (reduceMotion) {
        _logoVisible = true;
        _logoShifted = true;

        _showSpinner = true;
        _schedule(const Duration(milliseconds: 220), () {
          _animationDone = true;
          _tryFinish();
        });
      } else {
        _startSequence();
      }
    }
  }

  @override
  void didUpdateWidget(covariant ZuoyetieSplashOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.ready && widget.ready) {
      _tryFinish();
    }
  }

  void _schedule(Duration delay, VoidCallback fn) {
    _timers.add(
      Timer(delay, () {
        if (!mounted) return;
        fn();
      }),
    );
  }

  void _startSequence() {
    // Stage 1: Logo fade + scale in
    _schedule(const Duration(milliseconds: 16), () {
      setState(() => _logoVisible = true);
    });
    // Stage 2: Logo shrinks & shifts left (~260ms)
    _schedule(const Duration(milliseconds: 260), () {
      setState(() {
        _logoShifted = true;
        _showSpinner = true;
      });
    });
    _schedule(const Duration(milliseconds: 1460), () {
      _animationDone = true;
      _tryFinish();
    });
  }

  void _tryFinish() {
    if (_exiting || !_animationDone || !widget.ready) return;
    setState(() => _exiting = true);
    _schedule(const Duration(milliseconds: 120), () {
      widget.onFinished();
    });
  }

  void _handleTapSkip() {
    if (!widget.ready || _exiting) return;
    _animationDone = true;
    _tryFinish();
  }

  @override
  void dispose() {
    for (final Timer t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bg = Theme.of(context).scaffoldBackgroundColor;
    final Color primary = Theme.of(context).colorScheme.primary;
    final Color wordColor = isDark
        ? const Color(0xFFEAF3EF)
        : const Color(0xFF132923);
    final Color subColor = isDark
        ? const Color(0xFFA5BAB2)
        : const Color(0xFF5A7068);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _handleTapSkip,
      child: AnimatedOpacity(
        opacity: _exiting ? 0.0 : 1.0,
        duration: const Duration(milliseconds: 112),
        curve: Curves.easeOut,
        child: ColoredBox(
          color: bg,
          child: SafeArea(
            child: Stack(
              children: <Widget>[
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          AnimatedOpacity(
                            opacity: _logoVisible ? 1.0 : 0.0,
                            duration: const Duration(milliseconds: 152),
                            curve: Curves.easeOutCubic,
                            child: AnimatedScale(
                              scale: _logoVisible ? 1.0 : 0.84,
                              duration: const Duration(milliseconds: 152),
                              curve: Curves.easeOutBack,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 136),
                                curve: Curves.easeInOutCubicEmphasized,
                                width: _logoShifted ? 54 : 84,
                                height: _logoShifted ? 54 : 84,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: Image.asset(
                                    widget.logoAsset,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) => Container(
                                      decoration: BoxDecoration(
                                        color: primary,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      alignment: Alignment.center,
                                      child: const Icon(
                                        Icons.menu_book_rounded,
                                        color: Colors.white,
                                        size: 32,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 136),
                            curve: Curves.easeInOutCubicEmphasized,
                            child: !_logoShifted
                                ? const SizedBox.shrink()
                                : Padding(
                                    padding: const EdgeInsets.only(left: 16),
                                    child: SizedBox(
                                      width: 146,
                                      height: 46,
                                      child: ClipRect(
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            '作业帖',
                                            style: TextStyle(
                                              color: wordColor,
                                              fontSize: 32,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: 1.5,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      SizedBox(
                        height: 28,
                        child: AnimatedOpacity(
                          opacity: _showSpinner ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 104),
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.6,
                              color: primary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 24,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          ClipOval(
                            child: Image.asset(
                              widget.authorAvatarAsset,
                              width: 26,
                              height: 26,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => CircleAvatar(
                                radius: 13,
                                backgroundColor: primary.withValues(
                                  alpha: 0.14,
                                ),
                                child: Icon(
                                  Icons.person_rounded,
                                  size: 16,
                                  color: primary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            widget.authorName,
                            style: TextStyle(
                              color: subColor,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                      if (widget.ready && !_animationDone) ...<Widget>[
                        const SizedBox(height: 6),
                        Text(
                          '轻触跳过',
                          style: TextStyle(
                            color: subColor.withValues(alpha: 0.65),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (widget.imageUrl.isNotEmpty)
                  Positioned.fill(
                    child: Image.network(
                      widget.imageUrl,
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      frameBuilder: (context, picture, frame, _) {
                        if (frame == null) return const SizedBox.shrink();
                        return ColoredBox(
                          color: Colors.white,
                          child: Column(
                            children: [
                              Expanded(child: SizedBox.expand(child: picture)),
                              SafeArea(
                                top: false,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16,
                                    horizontal: 12,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: DefaultTextStyle(
                                      style: const TextStyle(
                                        color: Color(0xFF172820),
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Image.asset(
                                            widget.logoAsset,
                                            width: 36,
                                            height: 36,
                                          ),
                                          const SizedBox(width: 8),
                                          const Text('作业帖'),
                                          const SizedBox(width: 28),
                                          ClipOval(
                                            child: Image.asset(
                                              widget.authorAvatarAsset,
                                              width: 36,
                                              height: 36,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(widget.authorName),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
