import 'package:flutter/material.dart';

import '../../ui/motion.dart';
import '../../ui/interaction_sounds.dart';

/// A minimal, peak-craft tactile time picker for Studli class scheduling.
///
/// Supports 12-hour hours, exact single-minute selection, AM/PM toggle,
/// quick-duration shortcuts (+50m, +80m, +1h30m, +2h), and tactile haptics.
class StudliTimePicker extends StatefulWidget {
  final int initialMinutes;
  final ValueChanged<int> onTimeChanged;
  final int? relativeStartMinutes;
  final ValueChanged<int>? onDurationSelected;

  const StudliTimePicker({
    super.key,
    required this.initialMinutes,
    required this.onTimeChanged,
    this.relativeStartMinutes,
    this.onDurationSelected,
  });

  @override
  State<StudliTimePicker> createState() => _StudliTimePickerState();
}

class _StudliTimePickerState extends State<StudliTimePicker> {
  late int _hour12;
  late int _minute;
  late bool _isPm;
  late FixedExtentScrollController _hourController;
  late FixedExtentScrollController _minuteController;
  bool _hourUserScroll = false, _minuteUserScroll = false;

  static final List<int> _minutes = List<int>.generate(60, (i) => i);

  @override
  void initState() {
    super.initState();
    InteractionSounds.prepare();
    _initTime(widget.initialMinutes);
    _hourController = FixedExtentScrollController(initialItem: _hour12 - 1);
    final minuteIndex = _closestMinuteIndex(_minute);
    _minuteController = FixedExtentScrollController(initialItem: minuteIndex);
  }

  void _initTime(int totalMinutes) {
    final clamped = totalMinutes.clamp(0, 1439);
    final hour24 = clamped ~/ 60;
    _minute = clamped % 60;
    _isPm = hour24 >= 12;
    _hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  }

  int _closestMinuteIndex(int minute) {
    var closestIdx = 0;
    var minDiff = 100;
    for (var i = 0; i < _minutes.length; i++) {
      final diff = (_minutes[i] - minute).abs();
      if (diff < minDiff) {
        minDiff = diff;
        closestIdx = i;
      }
    }
    return closestIdx;
  }

  int get _computedTotalMinutes {
    final h24 = _isPm
        ? (_hour12 == 12 ? 12 : _hour12 + 12)
        : (_hour12 == 12 ? 0 : _hour12);
    return (h24 * 60 + _minute).clamp(0, 1439);
  }

  void _notify() {
    widget.onTimeChanged(_computedTotalMinutes);
  }

  @override
  void didUpdateWidget(covariant StudliTimePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialMinutes != widget.initialMinutes) {
      _initTime(widget.initialMinutes);
      final targetHourIdx = _hour12 - 1;
      final targetMinIdx = _closestMinuteIndex(_minute);
      if (_hourController.hasClients &&
          _hourController.selectedItem != targetHourIdx) {
        _hourController.jumpToItem(targetHourIdx);
      }
      if (_minuteController.hasClients &&
          _minuteController.selectedItem != targetMinIdx) {
        _minuteController.jumpToItem(targetMinIdx);
      }
    }
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  Widget _soundWheel({required bool hour, required Widget child}) =>
      NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth != 0) return false;
          if (notification is ScrollStartNotification &&
              notification.dragDetails != null) {
            if (hour) {
              _hourUserScroll = true;
            } else {
              _minuteUserScroll = true;
            }
          } else if (notification is ScrollEndNotification) {
            if (hour) {
              _hourUserScroll = false;
            } else {
              _minuteUserScroll = false;
            }
          }
          return false;
        },
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surfaceContainerHighest.withValues(
      alpha: 0.5,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Quick duration jumpers (if picking an end time relative to start)
        if (widget.relativeStartMinutes != null) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final dur in const [50, 80, 90, 120])
                InkWell(
                  onTap: () {
                    Haptics.select(context);
                    final newEnd = (widget.relativeStartMinutes! + dur).clamp(
                      0,
                      1439,
                    );
                    widget.onDurationSelected?.call(newEnd);
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 44,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant.withValues(
                              alpha: 0.3,
                            ),
                          ),
                        ),
                        child: Text(
                          dur >= 60 && dur % 60 == 0
                              ? '+${dur ~/ 60}h'
                              : dur >= 60
                              ? '+${dur ~/ 60}h ${dur % 60}m'
                              : '+$dur min',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],

        // Tactile Drum Roller
        Container(
          height: 128,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Center selection bar
              Container(
                height: 40,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
              ),

              // Two scroll wheels + AM/PM toggle
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Hour Wheel (1..12)
                  _soundWheel(
                    hour: true,
                    child: SizedBox(
                      width: 64,
                      child: ListWheelScrollView.useDelegate(
                        controller: _hourController,
                        itemExtent: 40,
                        physics: const FixedExtentScrollPhysics(),
                        perspective: 0.003,
                        diameterRatio: 1.2,
                        onSelectedItemChanged: (index) {
                          if (_hourUserScroll) {
                            Haptics.select(context);
                            InteractionSounds.play('tick');
                          }
                          setState(() {
                            _hour12 = index + 1;
                          });
                          _notify();
                        },
                        childDelegate: ListWheelChildBuilderDelegate(
                          childCount: 12,
                          builder: (context, index) {
                            final h = index + 1;
                            final isSelected = h == _hour12;
                            return Center(
                              child: Text(
                                '$h',
                                style: TextStyle(
                                  fontSize: isSelected ? 20 : 16,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: isSelected
                                      ? theme.colorScheme.onSurface
                                      : theme.colorScheme.onSurface.withValues(
                                          alpha: 0.38,
                                        ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),

                  Text(
                    ':',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),

                  // Minute Wheel (:00 .. :55)
                  _soundWheel(
                    hour: false,
                    child: SizedBox(
                      width: 64,
                      child: ListWheelScrollView.useDelegate(
                        controller: _minuteController,
                        itemExtent: 40,
                        physics: const FixedExtentScrollPhysics(),
                        perspective: 0.003,
                        diameterRatio: 1.2,
                        onSelectedItemChanged: (index) {
                          if (_minuteUserScroll) {
                            Haptics.select(context);
                            InteractionSounds.play('tick');
                          }
                          setState(() {
                            _minute = _minutes[index];
                          });
                          _notify();
                        },
                        childDelegate: ListWheelChildBuilderDelegate(
                          childCount: _minutes.length,
                          builder: (context, index) {
                            final m = _minutes[index];
                            final isSelected = m == _minute;
                            return Center(
                              child: Text(
                                m.toString().padLeft(2, '0'),
                                style: TextStyle(
                                  fontSize: isSelected ? 20 : 16,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: isSelected
                                      ? theme.colorScheme.onSurface
                                      : theme.colorScheme.onSurface.withValues(
                                          alpha: 0.38,
                                        ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 12),

                  // AM / PM Segmented Capsule
                  Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.all(2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _AmPmButton(
                          label: 'AM',
                          selected: !_isPm,
                          onTap: () {
                            if (_isPm) {
                              Haptics.select(context);
                              setState(() => _isPm = false);
                              _notify();
                            }
                          },
                        ),
                        _AmPmButton(
                          label: 'PM',
                          selected: _isPm,
                          onTap: () {
                            if (!_isPm) {
                              Haptics.select(context);
                              setState(() => _isPm = true);
                              _notify();
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AmPmButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _AmPmButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 40,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? theme.colorScheme.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected
                  ? theme.colorScheme.onSurface
                  : theme.colorScheme.onSurface.withValues(alpha: 0.45),
            ),
          ),
        ),
      ),
    );
  }
}
