import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'page_column.dart';

Object? _current;

/// Shows [snackBar] as a card just under the app bar, instead of Flutter's bottom
/// snackbar (which sits above the iOS home-indicator inset, leaving a large gap).
/// Uses the SnackBar's content, backgroundColor, elevation, action and duration.
/// Dismissed by swiping up, tapping the action, timeout, or any touch elsewhere
/// (e.g. opening the drawer). A new banner replaces the one showing.
///
/// Hosted in the Scaffold's MaterialBanner slot (via ScaffoldMessenger) so it is
/// part of the page: the drawer slides over it, and it carries over to the next
/// page on Navigator.pop. The MaterialBanner itself is an invisible container;
/// the card runs its own enter/exit animations, then the container is removed.
void showTopSnackBar(BuildContext context, SnackBar snackBar) {
  final messenger = ScaffoldMessenger.of(context);
  final token = Object();
  _current = token;
  messenger
    ..removeCurrentMaterialBanner()
    ..showMaterialBanner(MaterialBanner(
      content: _TopSnackBar(
        snackBar: snackBar,
        onDone: () {
          // Every Scaffold showing the banner (e.g. both pages mid-transition)
          // has its own card; only remove the banner if it is still this one.
          if (!identical(_current, token)) return;
          _current = null;
          messenger.removeCurrentMaterialBanner();
        },
      ),
      actions: const [SizedBox.shrink()], // required; adds 8+8 right padding
      elevation: 0.01, // non-zero: overlay the page instead of pushing it down
      backgroundColor: Colors.transparent,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      padding: EdgeInsets.zero,
      margin: EdgeInsets.zero,
      minActionBarHeight: 0,
    ));
}

class _TopSnackBar extends StatefulWidget {
  const _TopSnackBar({required this.snackBar, required this.onDone});

  final SnackBar snackBar;
  final VoidCallback onDone;

  @override
  State<_TopSnackBar> createState() => _TopSnackBarState();
}

class _TopSnackBarState extends State<_TopSnackBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
    reverseDuration: const Duration(milliseconds: 500),
  )..forward();
  final _barKey = GlobalKey();
  Timer? _timer;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.snackBar.duration, _dismiss);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  // Any touch outside the banner means the user moved on: dismiss.
  void _onPointer(PointerEvent event) {
    if (event is! PointerDownEvent) return;
    final box = _barKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null &&
        (box.localToGlobal(Offset.zero) & box.size).contains(event.position)) {
      return;
    }
    _dismiss();
  }

  void _dismiss() {
    _timer?.cancel();
    if (!mounted || _dismissing) return;
    _dismissing = true;
    _controller.reverse().then((_) => widget.onDone());
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final snackTheme = theme.snackBarTheme;
    final bar = widget.snackBar;
    final action = bar.action;
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    // Left 16 + MaterialBanner's 16 on the right = 16pt each side.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 0, 0),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: PageWidth.dialog),
          child: FadeTransition(
            opacity: curve,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, -1), end: Offset.zero)
                  .animate(curve),
              child: Dismissible(
                key: const ValueKey('top-snack-bar'),
                direction: DismissDirection.up,
                onDismissed: (_) {
                  _timer?.cancel();
                  widget.onDone();
                },
                child: Material(
                  key: _barKey,
                  color: bar.backgroundColor ??
                      snackTheme.backgroundColor ??
                      theme.colorScheme.inverseSurface,
                  elevation: bar.elevation ?? snackTheme.elevation ?? 6,
                  shape: snackTheme.shape ??
                      RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding:
                        EdgeInsets.fromLTRB(16, 12, action == null ? 16 : 8, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: DefaultTextStyle(
                            style: snackTheme.contentTextStyle ??
                                const TextStyle(color: Colors.white),
                            child: bar.content,
                          ),
                        ),
                        if (action != null)
                          TextButton(
                            onPressed: () {
                              action.onPressed();
                              _dismiss();
                            },
                            child: Text(
                              action.label,
                              style: TextStyle(
                                color: action.textColor ??
                                    snackTheme.actionTextColor ??
                                    Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
