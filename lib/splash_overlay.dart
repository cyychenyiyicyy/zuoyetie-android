import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Exact 4-stage Zuoyetie v2.0 splash screen animation:
/// 1. Centered Logo fades in + scales (0.85 -> 1.0)
/// 2. Logo shrinks & shifts left
/// 3. Bold dark word carousel appears right of Logo: 通知帖 -> 课表帖 -> 公告帖 -> 作业帖 (~0.5s each)
/// 4. Subtle green MD3 spinner appears below; dismisses smoothly ONLY when both animation & real data load finish.
/// Bottom center: circular offline HidaTerm avatar + name. Supports tap-to-skip once ready & reduced motion.
class ZuoyetieSplashOverlay extends StatefulWidget {
  const ZuoyetieSplashOverlay({
    super.key,
    required this.ready,
    required this.onFinished,
    this.logoAsset = 'assets/logo.png',
    this.authorAvatarAsset = 'assets/author_avatar.png',
    this.authorName = 'HidaTerm',
  });

  final bool ready;
  final VoidCallback onFinished;
  final String logoAsset;
  final String authorAvatarAsset;
  final String authorName;

  @override
  State<ZuoyetieSplashOverlay> createState() => _ZuoyetieSplashOverlayState();
}

class _ZuoyetieSplashOverlayState extends State<ZuoyetieSplashOverlay> {
  static const List<String> _words = <String>['通知帖', '课表帖', '公告帖', '作业帖'];

  bool _logoVisible = false;
  bool _logoShifted = false;
  int _wordIndex = -1;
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
        _wordIndex = _words.length - 1;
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
        _wordIndex = 0; // 通知帖
      });
    });
    // Stage 3: Carousel (~300ms per step so each word is clearly readable)
    _schedule(const Duration(milliseconds: 560), () {
      setState(() => _wordIndex = 1); // 课表帖
    });
    _schedule(const Duration(milliseconds: 860), () {
      setState(() => _wordIndex = 2); // 公告帖
    });
    _schedule(const Duration(milliseconds: 1160), () {
      setState(() {
        _wordIndex = 3; // 作业帖 (final)
        _showSpinner = true;
      });
    });
    // Stage 4: Ready gate (~1.52s total animation)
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
                            child: _wordIndex < 0
                                ? const SizedBox.shrink()
                                : Padding(
                                    padding: const EdgeInsets.only(left: 16),
                                    child: SizedBox(
                                      width: 146,
                                      height: 46,
                                      child: ClipRect(
                                        child: AnimatedSwitcher(
                                          duration: const Duration(
                                            milliseconds: 112,
                                          ),
                                          switchInCurve: Curves.easeOutCubic,
                                          switchOutCurve: Curves.easeInCubic,
                                          transitionBuilder:
                                              (
                                                Widget child,
                                                Animation<double> anim,
                                              ) {
                                                final Animation<Offset> slide =
                                                    Tween<Offset>(
                                                      begin: const Offset(
                                                        0,
                                                        0.55,
                                                      ),
                                                      end: Offset.zero,
                                                    ).animate(anim);
                                                return FadeTransition(
                                                  opacity: anim,
                                                  child: SlideTransition(
                                                    position: slide,
                                                    child: child,
                                                  ),
                                                );
                                              },
                                          child: Align(
                                            key: ValueKey<int>(_wordIndex),
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              _words[_wordIndex],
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
