import 'package:material_ui/material_ui.dart';
import 'package:path_parsing/path_parsing.dart';

import 'theme.dart';

/// Marques des services mis en avant, dessinées en vectoriel et posées
/// directement sur le fond : plus de bannière Android dans une case d'une
/// autre couleur (demande de Marius, 2026-12-03). Les tracés viennent de
/// Simple Icons (CC0, simpleicons.org), dans leur grille de 24 × 24 ; les
/// marques restent celles de leurs propriétaires et ne servent qu'à
/// reconnaître l'appli.
enum Marque {
  netflix(Color(0xFFE50914)),
  canal(Color(0xFFFFFFFF)),
  youtube(Color(0xFFFF0000)),
  twitch(Color(0xFF9146FF)),
  deezer(Color(0xFFA238FF));

  const Marque(this.couleur);

  /// Couleur de la marque, reprise aussi par le halo du focus.
  final Color couleur;

  /// La marque d'un service du catalogue, par son nom affiché.
  static Marque? depuisNom(String nom) => switch (nom) {
    'Netflix' => netflix,
    'Canal+' => canal,
    'YouTube' => youtube,
    'Twitch' => twitch,
    'Deezer' => deezer,
    _ => null,
  };
}

const _traces = <Marque, String>{
  Marque.netflix:
      'm5.398 0 8.348 23.602c2.346.059 4.856.398 4.856.398L10.113 0H5.398zm8.489 '
      '0v9.172l4.715 13.33V0h-4.715zM5.398 1.5V24c1.873-.225 2.81-.312 '
      '4.715-.398V14.83L5.398 1.5z',
  Marque.youtube:
      'M23.498 6.186a3.016 3.016 0 0 0-2.122-2.136C19.505 3.545 12 3.545 12 '
      '3.545s-7.505 0-9.377.505A3.017 3.017 0 0 0 .502 6.186C0 8.07 0 12 0 '
      '12s0 3.93.502 5.814a3.016 3.016 0 0 0 2.122 2.136c1.871.505 9.376.505 '
      '9.376.505s7.505 0 9.377-.505a3.015 3.015 0 0 0 2.122-2.136C24 15.93 24 '
      '12 24 12s0-3.93-.502-5.814zM9.545 15.568V8.432L15.818 12l-6.273 3.568z',
  Marque.twitch:
      'M11.571 4.714h1.715v5.143H11.57zm4.715 0H18v5.143h-1.714zM6 0L1.714 '
      '4.286v15.428h5.143V24l4.286-4.286h3.428L22.286 12V0zm14.571 '
      '11.143l-3.428 3.428h-3.429l-3 3v-3H6.857V1.714h13.714Z',
  Marque.deezer:
      'M.693 10.024c.381 0 .693-1.256.693-2.807 0-1.55-.312-2.807-.693-2.807C.312 '
      '4.41 0 5.666 0 7.217s.312 2.808.693 2.808ZM21.038 1.56c-.364 0-.684.805-.91 '
      '2.096C19.765 1.446 19.184 0 18.526 0c-.78 0-1.464 2.036-1.784 5-.312-2.158-'
      '.788-3.536-1.325-3.536-.745 0-1.386 2.704-1.62 6.472-.442-1.932-1.083-3.145-'
      '1.793-3.145s-1.35 1.213-1.793 3.145c-.242-3.76-.874-6.463-1.628-6.463-.537 '
      '0-1.013 1.378-1.325 3.535C6.938 2.036 6.262 0 5.474 0c-.658 0-1.247 1.447-'
      '1.602 3.665-.217-1.291-.546-2.105-.91-2.105-.675 0-1.221 2.807-1.221 6.272 '
      '0 3.466.546 6.273 1.221 6.273.277 0 .537-.476.736-1.273.32 2.928.996 4.938 '
      '1.776 4.938.606 0 1.143-1.204 1.507-3.11.251 3.622.875 6.195 1.602 '
      '6.195.46 0 .875-1.023 1.187-2.677C10.142 21.6 11 24 12.004 24c1.005 0 '
      '1.863-2.4 2.235-5.822.312 1.654.727 2.677 1.186 2.677.728 0 1.352-2.573 '
      '1.603-6.195.364 1.906.9 3.11 1.507 3.11.78 0 1.455-2.01 1.775-4.938.208.797'
      '.46 1.273.737 1.273.675 0 1.22-2.807 1.22-6.273-.008-3.457-.553-6.272-1.23-'
      '6.272ZM23.307 10.024c.381 0 .693-1.256.693-2.807 0-1.55-.312-2.807-.693-'
      '2.807-.381 0-.693 1.256-.693 2.807s.312 2.808.693 2.808Z',
};

final _chemins = <Marque, Path>{};

Path _chemin(Marque m) => _chemins.putIfAbsent(m, () {
  final p = Path();
  writeSvgPathDataToPath(_traces[m], _VersPath(p));
  return p;
});

/// La marque seule, à la hauteur demandée.
class LogoMarque extends StatelessWidget {
  const LogoMarque(this.marque, {super.key, this.taille = 72});

  final Marque marque;
  final double taille;

  @override
  Widget build(BuildContext context) {
    if (marque == Marque.canal) {
      // Pas de tracé libre pour Canal+ : son nom en capitales grasses.
      return SizedBox(
        height: taille,
        child: Center(
          child: Text.rich(
            TextSpan(
              text: 'CANAL',
              children: [
                // Le « + » du logo est plus gros que les lettres et détaché.
                TextSpan(
                  text: '\u200A+',
                  style: TextStyle(fontSize: taille * 0.62),
                ),
              ],
            ),
            maxLines: 1,
            style: TextStyle(
              fontFamily: Veilleuse.policeEtroite,
              fontWeight: FontWeight.w800,
              fontSize: taille * 0.5,
              height: 1,
              letterSpacing: -0.5,
              color: marque.couleur,
            ),
          ),
        ),
      );
    }
    return SizedBox.square(
      dimension: taille,
      child: CustomPaint(painter: _PeintreMarque(marque)),
    );
  }
}

class _PeintreMarque extends CustomPainter {
  const _PeintreMarque(this.marque);

  final Marque marque;

  @override
  void paint(Canvas canvas, Size taille) {
    final echelle = taille.shortestSide / 24;
    canvas.scale(echelle);
    if (marque == Marque.youtube) {
      // Le triangle est un trou dans le tracé : on le remplit de blanc.
      canvas.drawPath(
        Path()
          ..moveTo(9.2, 8)
          ..lineTo(16.3, 12)
          ..lineTo(9.2, 16)
          ..close(),
        Paint()..color = Colors.white,
      );
    }
    canvas.drawPath(_chemin(marque), Paint()..color = marque.couleur);
  }

  @override
  bool shouldRepaint(_PeintreMarque ancien) => ancien.marque != marque;
}

class _VersPath extends PathProxy {
  _VersPath(this.p);

  final Path p;

  @override
  void moveTo(double x, double y) => p.moveTo(x, y);

  @override
  void lineTo(double x, double y) => p.lineTo(x, y);

  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => p.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void close() => p.close();
}
