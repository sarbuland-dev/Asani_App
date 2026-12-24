import 'package:flutter/material.dart';

/// Colour tokens (DESIGN.md §3.1). Widgets use these, never raw hex values.
/// Palette 3 "Deep forest" (2026-11-21, D-43): only the logo colours,
/// forest green #004741 and cream #F0EDE4, plus status colours.
abstract final class AppColors {
  /// D-103: true while the app is in dark mode. Set by the app shell before it rebuilds; the colours marked with
  /// a getter below follow it. Brand fills (forest headers, buttons, covers) are the same in both modes.
  static bool dark = false;

  /// Green used for text and icons on the page: forest on light, mint on dark (D-103).
  static Color get accent => dark ? const Color(0xFFDAF1DE) : const Color(0xFF004741);

  /// Cream fill that flips: cream chips on light, a raised dark green on dark.
  static Color get raised => dark ? const Color(0xFF163832) : const Color(0xFFF0EDE4);

  // ---- forest (logo green)
  static const primary = Color(0xFF004741);
  static const primaryLight = Color(0xFF2C6E66);

  /// Light end of the header gradient; also chips and the active nav tab on
  /// green. Cream text on it stays above 4.5:1.
  static const primaryMid = Color(0xFF0B5A52);

  /// Pale green tint: selected tiles, info strips on white.
  static Color get primaryContainer => dark ? const Color(0xFF123C36) : const Color(0xFFDCE9E5);

  /// Soft green: back layers of the Home ticket stack, inactive dots on green.
  static const primarySoft = Color(0xFF9FC0B8);

  /// Text and icons on forest: the logo cream.
  static const onPrimary = Color(0xFFF0EDE4);

  /// Muted text on forest (sub-lines in headers).
  static const onPrimaryMuted = Color(0xFFC6D8D2);
  static const secondary = Color(0xFF0B5A52);

  // ---- strong fills (board -Dark pages): forest with cream on light, mint with near-black text on dark (D-104)
  /// Buttons, selected chips and days, "Live" pills, icon boxes.
  static Color get fill => dark ? const Color(0xFFDAF1DE) : primary;
  static Color get onFill => dark ? const Color(0xFF051F20) : onPrimary;
  static Color get onFillMuted => dark ? const Color(0xFF235347) : onPrimaryMuted;

  /// Round initials and quieter solid fills: forest on light, the header green on dark. Text on it is [onAvatar].
  static Color get avatar => dark ? const Color(0xFF235347) : primary;
  static Color get onAvatar => dark ? const Color(0xFFDAF1DE) : onPrimary;

  /// Background of the white pages (booking, token, login). White on light; clear on
  /// dark, like [scaffold].
  static Color get page => dark ? const Color(0x00000000) : surface;

  /// Background of every other page. Clear on dark, where [pageGlow] behind the page is the background.
  static Color get scaffold => dark ? const Color(0x00000000) : background;

  /// The half circles punched out of tickets on a white page: the colour of the page behind them.
  static Color get notch => dark ? background : surface;

  /// Darkest green: the floating nav and clinic card covers.
  static const navy = Color(0xFF00332E);
  static const primaryDeep = Color(0xFF00221F);

  // ---- cream (logo cream) and neutrals
  static const cream = Color(0xFFF0EDE4);
  static Color get surface => dark ? const Color(0xFF0B2B26) : const Color(0xFFFFFFFF);
  static Color get background => dark ? const Color(0xFF051F20) : const Color(0xFFFAF8F3);
  static Color get textPrimary => dark ? const Color(0xFFDAF1DE) : const Color(0xFF1A2A27);
  static Color get textSecondary => dark ? const Color(0xFF8EB69B) : const Color(0xFF5D6B66);

  /// Decoration only (chevrons, dividers). Fails 4.5:1: never use for text.
  static Color get textMuted => dark ? const Color(0xFF5E8277) : const Color(0xFF9AA39F);

  /// Light end of the finished-token header (cream text stays above 4.5:1).
  static const slate = Color(0xFF6B7773);
  static Color get border => dark ? const Color(0xFF163832) : const Color(0xFFE3DED1);
  static Color get borderStrong => dark ? const Color(0xFF235347) : const Color(0xFFC9C2B0);

  /// Cream fill: cards on white, chips, quiet buttons.
  static Color get muted => dark ? const Color(0xFF163832) : const Color(0xFFF0EDE4);

  // ---- status
  static Color get success => dark ? const Color(0xFF5FBF86) : const Color(0xFF2F7D4F);
  static Color get successText => dark ? const Color(0xFF8FD6A8) : const Color(0xFF1E5E3A);
  static Color get successContainer => dark ? const Color(0xFF12342A) : const Color(0xFFDCEFE3);
  static Color get warning => dark ? const Color(0xFFE0A458) : const Color(0xFFB45309);
  static Color get warningText => dark ? const Color(0xFFF3C98B) : const Color(0xFF92400E);
  static Color get warningContainer => dark ? const Color(0xFF2A2416) : const Color(0xFFFEF3E2);
  static Color get danger => dark ? const Color(0xFFE57373) : const Color(0xFFB91C1C);
  static Color get dangerText => dark ? const Color(0xFFF2A7A7) : const Color(0xFF991B1B);
  static Color get dangerContainer => dark ? const Color(0xFF3A1A1A) : const Color(0xFFFDE8E8);

  /// Blue is used only for "Your turn" (called state).
  static const info = Color(0xFF0369A1);
  static const infoDark = Color(0xFF075985);
  /// Blue for text and icons on the page: the same blue on light, a lighter one on dark.
  static Color get infoInk => dark ? const Color(0xFF7CC4EE) : info;

  static Color get infoContainer => dark ? const Color(0xFF0C2E44) : const Color(0xFFE0F2FE);

  /// Solid blue behind "Your turn" content. White-ish text on it is [onTurn].
  static Color get turn => dark ? const Color(0xFF1E4C6E) : info;
  static const onTurn = Color(0xFFFFFFFF);

  /// Round buttons on the "Your turn" screen.
  static Color get turnChip => dark ? const Color(0xFF163A56) : infoDark;

  /// The queue alert that drops in from the bottom. Cream text on it in both modes.
  static Color get toast => dark ? const Color(0xFF235347) : const Color(0xFF1A2A27);

  /// Edge of the clinic and doctor result cards.
  static Color get cardEdge => dark ? const Color(0xFF5E9478) : primaryLight;

  /// The two green cards on Home: the ends of their gradient.
  static (Color, Color) get actionCard =>
      dark ? const (Color(0xFF163832), Color(0xFF2A6153)) : const (primary, primaryLight);

  /// "Jumma break" chips: fill, edge, text.
  static (Color, Color, Color) get breakChip => dark
      ? const (Color(0xFF2A2416), Color(0xFF4A3D1F), Color(0xFFF3C98B))
      : const (Color(0xFFFFF8EA), Color(0xFFE7D7B5), Color(0xFF7A5A22));

  /// Speciality and relation tiles: soft green on light, raised dark green on dark; [tileEdge] is the border.
  static LinearGradient get tileGradient => LinearGradient(
      begin: const Alignment(-0.3, -1),
      end: const Alignment(0.3, 1),
      colors: dark ? const [Color(0xFF1B4038), Color(0xFF163832)] : const [Color(0xFFE8F1EE), Color(0xFFCDE2DA)]);
  static Color get tileEdge => dark ? const Color(0xFF235347) : const Color(0xFFB9D3CA);

  /// Photo cards of the family album: the card, the striped empty photo and its caption.
  static Color get polaroid => dark ? const Color(0xFF0B2B26) : const Color(0xFFFFFFFF);
  static (Color, Color) get polaroidStripes =>
      dark ? const (Color(0xFF163832), Color(0xFF123029)) : const (Color(0xFFF0EDE4), Color(0xFFE9E4D7));

  /// The full green pages (family album, add-a-photo, profile).
  static LinearGradient get albumGradient => LinearGradient(
      begin: const Alignment(-0.3, -1),
      end: const Alignment(0.3, 1),
      colors: dark
          ? const [Color(0xFF00221F), Color(0xFF0B2B26), Color(0xFF235347)]
          : const [Color(0xFF00221F), navy, primaryMid],
      stops: const [0, 0.55, 1]);

  /// One colour per person in the family charts (rings, tracks, avatars).
  static List<Color> get people => dark
      ? const [Color(0xFFDAF1DE), Color(0xFFF3C98B), Color(0xFF7CCDB5), Color(0xFF8EC5F0)]
      : const [primary, lime, primaryLight, primarySoft];

  // ---- follow-ups (approved exception: lime 400)
  static const lime = Color(0xFF8DAE3A);
  static const limeLight = Color(0xFF9DBB4C);
  static const onLime = Color(0xFF1F3306);
  static const onLimeMuted = Color(0xFF2E4A0A);

  /// Fill for chips and switches with cream text on the green header.
  static Color get headerChip => dark ? const Color(0xFF2C6153) : const Color(0xFF0B5A52);

  /// Back button / chips on the grey header of a finished token (board P5 S-11 Completed).
  static Color get headerChipGrey => dark ? const Color(0xFF2F6455) : const Color(0xFF717E79);
  static Color get avatarWarm => dark ? const Color(0xFF2A2416) : const Color(0xFFFEF3E2);
  static Color get avatarCool => dark ? const Color(0xFF123C36) : const Color(0xFFDCE9E5);

  /// Header gradient used across screens: flat forest with a soft light at the top on light, a soft green-to-deep
  /// gradient on dark. Nearly vertical, so nothing shows a seam at the top edge.
  static LinearGradient get headerGradient => dark
      ? const LinearGradient(begin: Alignment(-0.25, -1), end: Alignment(0.25, 1), colors: [Color(0xFF235347), Color(0xFF163832)])
      : const LinearGradient(begin: Alignment(0.5, -1), end: Alignment(-0.3, 1), colors: [Color(0xFF07524B), primary], stops: [0, 0.75]);

  /// The coloured page header: it floats above the page with a soft shadow (board, D-104).
  static BoxDecoration headerBox([double radius = 30]) => BoxDecoration(
        gradient: headerGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(radius)),
        boxShadow: dark
            ? const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8))]
            : const [BoxShadow(color: Color(0x2E00332E), blurRadius: 22, offset: Offset(0, 8))],
      );

  /// Depth under cards (board: 0 6 16 forest 8% on light, black 38% on dark).
  static List<BoxShadow> get cardShadow => dark
      ? const [BoxShadow(color: Color(0x61000000), blurRadius: 16, offset: Offset(0, 6))]
      : const [BoxShadow(color: Color(0x1400332E), blurRadius: 16, offset: Offset(0, 6))];

  /// Deeper shadow for the one card that matters most on a screen (live token, booking summary, slip).
  static List<BoxShadow> get liftShadow => dark
      ? const [BoxShadow(color: Color(0x80000000), blurRadius: 28, offset: Offset(0, 14))]
      : const [
          BoxShadow(color: Color(0x1F00332E), blurRadius: 30, offset: Offset(0, 14)),
          BoxShadow(color: Color(0x0D00332E), blurRadius: 6, offset: Offset(0, 2)),
        ];

  /// Small shadow under solid icon tiles and buttons on cards.
  static List<BoxShadow> get tileShadow => dark
      ? const [BoxShadow(color: Color(0x4D000000), blurRadius: 10, offset: Offset(0, 4))]
      : const [BoxShadow(color: Color(0x2600332E), blurRadius: 10, offset: Offset(0, 4))];

  /// The dark page: near-black green with a soft light from the top left corner. Null on light (flat page colour).
  static BoxDecoration? get pageGlow => dark
      ? const BoxDecoration(
          color: Color(0xFF051F20),
          gradient: RadialGradient(
              center: Alignment.topLeft, radius: 1.3, colors: [Color(0xFF274534), Color(0xFF051F20)], stops: [0, 0.6]),
        )
      : null;

  /// Card covers (clinic cards) and dark tickets.
  static LinearGradient get coverGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark ? const [primaryDeep, Color(0xFF0B2B26), Color(0xFF235347)] : const [primaryDeep, navy, primaryMid],
        stops: const [0, 0.65, 1],
      );

  /// Clinic card covers (board P2, 2026-11-29): soft pastel tops, an approved
  /// exception to the forest + cream palette. Green, peach, lavender, blue.
  static List<List<Color>> get clinicCovers => dark
      ? const [
          [Color(0xFF235347), Color(0xFF235347)],
          [Color(0xFF3A2618), Color(0xFF3A2618)],
          [Color(0xFF2A2540), Color(0xFF2A2540)],
          [Color(0xFF10304A), Color(0xFF10304A)],
        ]
      : const [
          [Color(0xFFE4F0EC), Color(0xFFCBE2DA)],
          [Color(0xFFFCEBDD), Color(0xFFF6D4BB)],
          [Color(0xFFEEEAF9), Color(0xFFD9D1F1)],
          [Color(0xFFE5EFF8), Color(0xFFCADDEE)],
        ];

  /// The Terms panel's sand tile (board P15).
  static Color get sandContainer => dark ? const Color(0xFF3A2616) : const Color(0xFFFBE7D6);
  static Color get sandInk => dark ? const Color(0xFFF0B98F) : const Color(0xFF9A4A1F);

  /// Amber note text on forest (board P10 mobile number panel).
  static const noteOnDark = Color(0xFFFDE68A);

  /// The envelope of the login pages (board P10): front light and dark, inside, flap back, folds.
  static const envelope = [Color(0xFFFFFDF8), Color(0xFFDCD4C0), Color(0xFFB9AF97), Color(0xFFCFC6B0), Color(0xFFCDC4AE)];

  /// The three intro pages (board P1): page, words, softer words, drawn line, plate.
  static List<({Color page, Color ink, Color soft, Color line, Color plate})> get intro => dark
      ? const [
          (page: Color(0xFF051F20), ink: Color(0xFFDAF1DE), soft: Color(0xFF8EB69B), line: Color(0xFF3F7565), plate: Color(0xFFDAF1DE)),
          (page: Color(0xFF0B2B26), ink: Color(0xFFDAF1DE), soft: Color(0xFF8EB69B), line: Color(0xFF163832), plate: Color(0xFF051F20)),
          (page: Color(0xFF093A60), ink: Color(0xFFEAF4FB), soft: Color(0xFFBCD6EA), line: Color(0xFF062A47), plate: Color(0xFFEAF4FB)),
        ]
      : const [
          (page: Color(0xFF004741), ink: Color(0xFFF0EDE4), soft: Color(0xFFBFD6CB), line: Color(0xFF3B8073), plate: Color(0xFFF0EDE4)),
          (page: Color(0xFFDAF1DE), ink: Color(0xFF004741), soft: Color(0xFF33574F), line: Color(0xFFE6EFE8), plate: Color(0xFFFFFFFF)),
          (page: Color(0xFF0B5E9E), ink: Color(0xFFFFFFFF), soft: Color(0xFFD5E8F6), line: Color(0xFF084A7E), plate: Color(0xFFFFFFFF)),
        ];

  /// Follow-up cards.
  static const limeGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [lime, limeLight],
  );

  /// Header of a finished (completed / cancelled) token.
  static LinearGradient get finishedGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark ? const [Color(0xFF235347), Color(0xFF163832)] : const [Color(0xFF5D6B66), slate],
      );

  static LinearGradient get calledGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark ? const [Color(0xFF163A56), Color(0xFF1E4C6E)] : const [infoDark, info],
      );
}

/// The same colours as [AppColors] in light mode, as constants. The clinic web has no dark mode and uses these, so
/// its widgets can stay `const` (D-103).
abstract final class LightColors {
  static const accent = Color(0xFF004741);
  static const raised = Color(0xFFF0EDE4);
  static const primaryContainer = Color(0xFFDCE9E5);
  static const surface = Color(0xFFFFFFFF);
  static const background = Color(0xFFFAF8F3);
  static const textPrimary = Color(0xFF1A2A27);
  static const textSecondary = Color(0xFF5D6B66);
  static const textMuted = Color(0xFF9AA39F);
  static const border = Color(0xFFE3DED1);
  static const borderStrong = Color(0xFFC9C2B0);
  static const muted = Color(0xFFF0EDE4);
  static const success = Color(0xFF2F7D4F);
  static const successText = Color(0xFF1E5E3A);
  static const successContainer = Color(0xFFDCEFE3);
  static const warning = Color(0xFFB45309);
  static const warningText = Color(0xFF92400E);
  static const warningContainer = Color(0xFFFEF3E2);
  static const danger = Color(0xFFB91C1C);
  static const dangerText = Color(0xFF991B1B);
  static const dangerContainer = Color(0xFFFDE8E8);
  static const infoContainer = Color(0xFFE0F2FE);
  static const avatarWarm = Color(0xFFFEF3E2);
  static const avatarCool = Color(0xFFDCE9E5);
  static const sandContainer = Color(0xFFFBE7D6);
  static const sandInk = Color(0xFF9A4A1F);
}
