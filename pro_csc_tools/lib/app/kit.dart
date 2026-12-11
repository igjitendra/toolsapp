import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'icons.dart';
import 'theme.dart';

/// Springy press scale feedback (matching the quiet tactile feel of the Android app).
class TapBounce extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scaleTo;
  final BorderRadius borderRadius;

  const TapBounce({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scaleTo = 0.97,
    this.borderRadius = BorderRadius.zero,
  });

  @override
  State<TapBounce> createState() => _TapBounceState();
}

class _TapBounceState extends State<TapBounce> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapUp: enabled ? (_) => setState(() => _down = false) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? widget.scaleTo : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: ClipRRect(borderRadius: widget.borderRadius, child: widget.child),
      ),
    );
  }
}

/// Radial glow surface with subtle film grain texture.
class GlowSurface extends StatelessWidget {
  final List<Color> colors;
  final double radius;
  final Widget child;
  final Alignment center;

  const GlowSurface({
    super.key,
    required this.colors,
    required this.radius,
    required this.child,
    this.center = const Alignment(0.85, 0.95),
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: CustomPaint(
        painter: _GlowPainter(colors, center),
        child: child,
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  final List<Color> colors;
  final Alignment center;
  _GlowPainter(this.colors, this.center);

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(
      size.width * (0.5 + center.x * 0.5),
      size.height * (0.5 + center.y * 0.5),
    );
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = RadialGradient(
        center: center,
        radius: 1.25,
        colors: colors.reversed.toList(),
      ).createShader(rect);
    canvas.drawRect(rect, paint);

    // Light deterministic grain speckles.
    final dotPaint = Paint()..color = Colors.white.withValues(alpha: 0.035);
    final rng = math.Random(42);
    final count = (size.width * size.height / 180).clamp(40, 260).toInt();
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(
        Offset(rng.nextDouble() * size.width, rng.nextDouble() * size.height),
        0.9,
        dotPaint,
      );
    }
    final _ = c;
  }

  @override
  bool shouldRepaint(_GlowPainter oldDelegate) => oldDelegate.colors != colors;
}

class GroupLabel extends StatelessWidget {
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool first;
  final bool caps;

  const GroupLabel(
    this.text, {
    super.key,
    this.actionLabel,
    this.onAction,
    this.first = false,
    this.caps = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Padding(
      padding: EdgeInsets.only(top: first ? 8 : 22, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              caps ? text.toUpperCase() : text,
              style: caps ? AppType.caption(c.sub) : AppType.bold(c.ink),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (actionLabel != null && onAction != null)
            TapBounce(
              scaleTo: 0.92,
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(actionLabel!, style: AppType.label(c.accent)),
              ),
            ),
        ],
      ),
    );
  }
}

class GroupCard extends StatelessWidget {
  final List<Widget> children;
  const GroupCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadii.group),
        border: Border.all(color: c.lineStrong, width: 0.7),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Container(height: 0.6, color: c.line),
            children[i],
          ],
        ],
      ),
    );
  }
}

class ListRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? value;
  final Widget? leading;
  final Widget? trailing;
  final bool chevron;
  final bool danger;
  final Color? titleColor;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.leading,
    this.trailing,
    this.chevron = false,
    this.danger = false,
    this.titleColor,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final fg = titleColor ?? (danger ? c.accent : c.ink);
    return TapBounce(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppType.item(fg),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: AppType.small(c.sub),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            if (value != null && value!.isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(value!, style: AppType.small(c.sub)),
            ],
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (chevron) ...[
              const SizedBox(width: 4),
              MdiIcon(Mdi.chevronRight, size: 18, color: c.faint),
            ],
          ],
        ),
      ),
    );
  }
}

enum BtnKind { primary, accent, secondary, danger }

class AppBtn extends StatelessWidget {
  final String label;
  final int? icon;
  final BtnKind kind;
  final bool busy;
  final bool enabled;
  final double height;
  final VoidCallback? onTap;

  const AppBtn(
    this.label, {
    super.key,
    this.icon,
    this.kind = BtnKind.primary,
    this.busy = false,
    this.enabled = true,
    this.height = 52,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final bg = switch (kind) {
      BtnKind.primary => c.ink,
      BtnKind.accent => c.accent,
      BtnKind.secondary => c.surface,
      BtnKind.danger => c.accent,
    };
    final fg = switch (kind) {
      BtnKind.primary => c.onInk,
      BtnKind.accent => Colors.white,
      BtnKind.secondary => c.ink,
      BtnKind.danger => Colors.white,
    };
    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: TapBounce(
        scaleTo: 0.97,
        borderRadius: BorderRadius.circular(AppRadii.control),
        onTap: (enabled && !busy) ? onTap : null,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadii.control),
            border: kind == BtnKind.secondary
                ? Border.all(color: c.lineStrong, width: 1)
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy) ...[
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                ),
                const SizedBox(width: 10),
              ] else if (icon != null) ...[
                MdiIcon(icon!, size: 19, color: fg),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  style: AppType.button(fg),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FilterChipPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const FilterChipPill(
    this.label,
    this.selected, {
    super.key,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return TapBounce(
      scaleTo: 0.94,
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? c.ink : c.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? c.ink : c.lineStrong),
        ),
        child: Text(
          label,
          style: AppType.label(selected ? c.onInk : c.sub),
        ),
      ),
    );
  }
}

class SegmentedPill<T> extends StatelessWidget {
  final List<(T, String)> items;
  final T value;
  final List<int>? icons;
  final ValueChanged<T> onChanged;

  const SegmentedPill({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    this.icons,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    if (items.isEmpty) return const SizedBox.shrink();
    final idx = items.indexWhere((e) => e.$1 == value);
    final activeIdx = idx < 0 ? 0 : idx;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      child: LayoutBuilder(
        builder: (_, box) {
          final slotW = box.maxWidth / items.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                left: slotW * activeIdx,
                top: 0,
                bottom: 0,
                width: slotW,
                child: Container(
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.07),
                        blurRadius: 5,
                        offset: const Offset(0, 1.5),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: TapBounce(
                        scaleTo: 0.96,
                        borderRadius: BorderRadius.circular(9),
                        onTap: () => onChanged(items[i].$1),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 9,
                            horizontal: 6,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (icons != null && i < icons!.length) ...[
                                MdiIcon(
                                  icons![i],
                                  size: 16,
                                  color: i == activeIdx ? c.ink : c.sub,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: AnimatedDefaultTextStyle(
                                  duration: const Duration(milliseconds: 180),
                                  style: AppType.label(
                                    i == activeIdx ? c.ink : c.sub,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  child: Text(items[i].$2),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Smoothly expands and fades conditional sections (options, progress, results).
class SmoothReveal extends StatelessWidget {
  final bool visible;
  final Widget child;

  const SmoothReveal({
    super.key,
    required this.visible,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (w, anim) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(anim),
            child: w,
          ),
        ),
        child: visible ? child : const SizedBox.shrink(),
      ),
    );
  }
}

class SearchBox extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  const SearchBox({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      child: Row(
        children: [
          MdiIcon(Mdi.magnify, size: 20, color: c.sub),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: AppType.body(c.ink),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: hint,
                hintStyle: AppType.body(c.faint),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                controller.clear();
                onChanged('');
              },
              child: MdiIcon(Mdi.closeCircle, size: 18, color: c.faint),
            ),
        ],
      ),
    );
  }
}

enum DocKind { pdf, docx, jpg, zip, text }

DocKind docKindOf(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.docx')) return DocKind.docx;
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png')) {
    return DocKind.jpg;
  }
  if (lower.endsWith('.zip')) return DocKind.zip;
  if (lower.endsWith('.txt') || lower.endsWith('.md')) return DocKind.text;
  return DocKind.pdf;
}

class DocGlyph extends StatelessWidget {
  final DocKind kind;
  const DocGlyph([this.kind = DocKind.pdf, Key? key]) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final (label, bg, fg) = switch (kind) {
      DocKind.pdf => ('PDF', const Color(0xFFFEE2E2), const Color(0xFF991B1B)),
      DocKind.docx => ('DOC', const Color(0xFFD7EFFF), const Color(0xFF1D4ED8)),
      DocKind.jpg => ('IMG', const Color(0xFFDCFCE7), const Color(0xFF15803D)),
      DocKind.zip => ('ZIP', const Color(0xFFF3E8FF), const Color(0xFF7E22CE)),
      DocKind.text => ('TXT', const Color(0xFFF1F5F9), const Color(0xFF334155)),
    };
    return Container(
      width: 36,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Poppins',
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class FolderGlyph extends StatelessWidget {
  final double size;
  const FolderGlyph({super.key, this.size = 34});

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.accentSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: MdiIcon(Mdi.folderOutline, size: size * 0.56, color: c.accent),
    );
  }
}

class ToolArtTile extends StatelessWidget {
  final String id;
  final double size;
  final Color? bg;

  const ToolArtTile(this.id, {super.key, this.size = 46, this.bg});

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final glyph = switch (id) {
      'scan' => Mdi.cameraOutline,
      'passportPhoto' => Mdi.imageOutline,
      'cscIdCardMaker' => Mdi.accountSwitchOutline,
      'merge' => Mdi.plusBoxMultipleOutline,
      'alternate' => Mdi.swapHorizontal,
      'split' || 'splitText' || 'splitBookmarks' || 'splitHalf' || 'splitSize' || 'extractPages' =>
        Mdi.fileDocumentOutline,
      'deletePages' => Mdi.deleteSweepOutline,
      'reversePdf' => Mdi.swapHorizontal,
      'zip' => Mdi.folderZipOutline,
      'organize' => Mdi.viewGridOutline,
      'rotate' => Mdi.rotateRight,
      'flip' => Mdi.swapHorizontal,
      'nup' => Mdi.viewGridOutline,
      'crop' => Mdi.crop,
      'removeBlankPages' => Mdi.deleteSweepOutline,
      'grayscalePdf' => Mdi.imageFilterBlackWhite,
      'fillSign' => Mdi.drawPen,
      'rubberStamp' => Mdi.drawPen,
      'watermark' => Mdi.formatText,
      'pageNumbers' => Mdi.fileDocumentEditOutline,
      'redact' => Mdi.eraser,
      'metadata' => Mdi.informationOutline,
      'qrPdf' => Mdi.qrcode,
      'compress' => Mdi.resize,
      'ocr' => Mdi.textRecognition,
      'unlock' || 'password' => Mdi.shieldCheckOutline,
      'imagesToPdf' => Mdi.imageMultipleOutline,
      'pdfToImages' => Mdi.fileImageOutline,
      'pdfToText' => Mdi.formatText,
      'pdfToDocx' => Mdi.fileWordOutline,
      'comparePdfs' => Mdi.magnify,
      'qrGeneratorStudio' => Mdi.qrcode,
      'photoSignJoiner' => Mdi.imageMultipleOutline,
      'imageKbStudio' => Mdi.resize,
      'resumeBuilder' => Mdi.fileDocumentOutline,
      'pvcPrintStudio' => Mdi.printerOutline,
      'cscCalculators' => Mdi.chartBar,
      'notebookSticker' => Mdi.tagOutline,
      'coverLetter' => Mdi.fileDocumentEditOutline,
      'farmerDirectory' => Mdi.web,
      'selfDeclaration' => Mdi.fileDocumentOutline,
      'cscAffidavit' => Mdi.shieldCheckOutline,
      'salarySlip' => Mdi.currencyInr,
      'whatsappDirect' => Mdi.whatsapp,
      'passwordGen' => Mdi.shieldCheckOutline,
      'typingTest' => Mdi.formatText,
      'farmerIdCard' => Mdi.accountSwitchOutline,
      'colorPicker' => Mdi.eyedropper,
      'workflow' => Mdi.tuneVariant,
      _ => Mdi.filePdfBox,
    };
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg ?? c.sunken,
        borderRadius: BorderRadius.circular(AppRadii.tile),
      ),
      child: MdiIcon(glyph, size: size * 0.52, color: c.accent),
    );
  }
}

class BackHeader extends StatelessWidget {
  final String label;
  final VoidCallback onBack;
  const BackHeader(this.label, {super.key, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 10),
      child: TapBounce(
        scaleTo: 0.95,
        onTap: onBack,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MdiIcon(Mdi.chevronLeft, size: 26, color: c.ink),
              Text(label, style: AppType.item(c.ink).copyWith(fontSize: 16)),
            ],
          ),
        ),
      ),
    );
  }
}

class HeaderScanButton extends StatelessWidget {
  final VoidCallback onTap;
  const HeaderScanButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return TapBounce(
      scaleTo: 0.92,
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: c.accentSoft,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: c.accent.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MdiIcon(Mdi.cameraPlusOutline, size: 19, color: c.accent),
            const SizedBox(width: 6),
            Text('Scan', style: AppType.label(c.accent)),
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final Widget graphic;
  final String title;
  final String subtitle;
  final List<Widget> actions;

  const EmptyState({
    super.key,
    required this.graphic,
    required this.title,
    required this.subtitle,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        children: [
          graphic,
          const SizedBox(height: 16),
          Text(title, style: AppType.title(c.ink), textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(subtitle, style: AppType.body(c.sub), textAlign: TextAlign.center),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 22),
            for (final a in actions) ...[a, const SizedBox(height: 10)],
          ],
        ],
      ),
    );
  }
}

Future<String?> showPromptDialog(
  BuildContext context, {
  required String title,
  String initial = '',
  String? subtitle,
  String placeholder = '',
  String submitLabel = 'Save',
  String cancelLabel = 'Cancel',
  TextInputType keyboardType = TextInputType.text,
  bool obscure = false,
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) {
      final c = PaletteScope.of(ctx);
      return AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
        ),
        title: Text(title, style: AppType.title(c.ink).copyWith(fontSize: 20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (subtitle != null && subtitle.isNotEmpty) ...[
              Text(subtitle, style: AppType.small(c.sub)),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: controller,
              autofocus: true,
              obscureText: obscure,
              keyboardType: keyboardType,
              style: AppType.body(c.ink),
              decoration: InputDecoration(
                hintText: placeholder,
                filled: true,
                fillColor: c.sunken,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadii.control),
                  borderSide: BorderSide.none,
                ),
              ),
              onSubmitted: (v) => Navigator.of(ctx).pop(v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(cancelLabel, style: AppType.label(c.sub)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.accent),
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: Text(submitLabel, style: AppType.label(Colors.white)),
          ),
        ],
      );
    },
  );
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool danger = false,
  String? requireTyping,
}) async {
  final controller = TextEditingController();
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final c = PaletteScope.of(ctx);
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          final canConfirm = requireTyping == null ||
              controller.text.trim().toLowerCase() == requireTyping.toLowerCase();
          return AlertDialog(
            backgroundColor: c.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.card),
            ),
            title: Text(title, style: AppType.title(c.ink).copyWith(fontSize: 20)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message, style: AppType.body(c.sub)),
                if (requireTyping != null) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    onChanged: (_) => setLocal(() {}),
                    decoration: InputDecoration(
                      hintText: 'Type "$requireTyping"',
                      filled: true,
                      fillColor: c.sunken,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadii.control),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text('Cancel', style: AppType.label(c.sub)),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: danger ? c.accent : c.ink,
                ),
                onPressed: canConfirm ? () => Navigator.of(ctx).pop(true) : null,
                child: Text(confirmLabel, style: AppType.label(Colors.white)),
              ),
            ],
          );
        },
      );
    },
  );
  return res ?? false;
}

/// Dark Red native pull-to-refresh wrapper matching ProCscTools palette tokens.
class AppRefreshIndicator extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final Widget child;

  const AppRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: c.accent,
      backgroundColor: c.surface,
      strokeWidth: 2.6,
      displacement: 44,
      child: child,
    );
  }
}

/// Tactile spinning reload button for app headers (triggers refresh + rotates cleanly).
class HeaderReloadButton extends StatefulWidget {
  final Future<void> Function() onReload;
  final bool busy;
  final String tooltip;

  const HeaderReloadButton({
    super.key,
    required this.onReload,
    this.busy = false,
    this.tooltip = 'Refresh',
  });

  @override
  State<HeaderReloadButton> createState() => _HeaderReloadButtonState();
}

class _HeaderReloadButtonState extends State<HeaderReloadButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _localBusy = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    if (widget.busy) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant HeaderReloadButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final active = widget.busy || _localBusy;
    if (active && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!active && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.animateTo(0, duration: const Duration(milliseconds: 180));
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _handleTap() async {
    if (_localBusy || widget.busy) return;
    setState(() => _localBusy = true);
    _ctrl.repeat();
    try {
      await widget.onReload();
    } finally {
      if (mounted) {
        setState(() => _localBusy = false);
        if (!widget.busy) {
          _ctrl.stop();
          _ctrl.animateTo(0, duration: const Duration(milliseconds: 180));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    final active = widget.busy || _localBusy;
    return Tooltip(
      message: widget.tooltip,
      child: TapBounce(
        scaleTo: 0.9,
        borderRadius: BorderRadius.circular(999),
        onTap: _handleTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? c.accentSoft : c.surface,
            shape: BoxShape.circle,
            border: Border.all(
              color: active ? c.accent : c.lineStrong,
              width: 0.9,
            ),
          ),
          child: RotationTransition(
            turns: _ctrl,
            child: MdiIcon(
              Mdi.sync,
              size: 19,
              color: active ? c.accent : c.ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// Subtle animated reloading/syncing status bar with smooth reveal entrance.
class AnimatedReloadBanner extends StatelessWidget {
  final bool visible;
  final String label;

  const AnimatedReloadBanner({
    super.key,
    required this.visible,
    this.label = 'Refreshing workspace…',
  });

  @override
  Widget build(BuildContext context) {
    final c = PaletteScope.of(context);
    return SmoothReveal(
      visible: visible,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: c.accentSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.accent.withValues(alpha: 0.3), width: 0.8),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label, style: AppType.label(c.accent)),
            ),
          ],
        ),
      ),
    );
  }
}
