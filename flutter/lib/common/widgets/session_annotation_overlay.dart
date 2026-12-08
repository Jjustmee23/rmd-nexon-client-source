import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

/// Local-only session notes and on-screen pin markers for the controller.
class SessionAnnotationModel extends ChangeNotifier {
  final List<SessionPin> pins = [];
  String sessionNotes = '';

  void addPin({
    required double nx,
    required double ny,
    required String label,
  }) {
    pins.add(SessionPin(
      id: const Uuid().v4(),
      nx: nx,
      ny: ny,
      label: label,
    ));
    notifyListeners();
  }

  void clearPins() {
    if (pins.isEmpty) return;
    pins.clear();
    notifyListeners();
  }

  void setSessionNotes(String value) {
    sessionNotes = value;
    notifyListeners();
  }

  @override
  void dispose() {
    pins.clear();
    super.dispose();
  }
}

class SessionPin {
  final String id;
  final double nx;
  final double ny;
  final String label;

  SessionPin({
    required this.id,
    required this.nx,
    required this.ny,
    required this.label,
  });
}

/// Renders attention markers on top of the remote view (empty areas stay
/// transparent to hit-testing so remote mouse input still works).
class SessionPinsLayer extends StatelessWidget {
  const SessionPinsLayer({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        if (!w.isFinite || !h.isFinite || w <= 0 || h <= 0) {
          return const SizedBox.shrink();
        }
        return Consumer<SessionAnnotationModel>(
          builder: (context, m, _) {
            if (m.pins.isEmpty) return const SizedBox.shrink();
            return Stack(
              clipBehavior: Clip.none,
              children: [
                for (final p in m.pins)
                  Positioned(
                    left: p.nx * w - 20,
                    top: p.ny * h - 20,
                    child: _PinBubble(label: p.label),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _PinBubble extends StatelessWidget {
  final String label;

  const _PinBubble({required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: Colors.orangeAccent.shade700,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
            border: Border.all(color: Colors.white, width: 2),
          ),
          alignment: Alignment.center,
          child: const Icon(Icons.touch_app, color: Colors.white, size: 16),
        ),
        const SizedBox(height: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 160),
          child: Material(
            color: theme.colorScheme.surface.withValues(alpha: 0.92),
            elevation: 2,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
