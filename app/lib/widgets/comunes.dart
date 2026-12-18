import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import 'iconos.dart';

export 'iconos.dart';

/// Componentes con el mismo aspecto que el prototipo web (`css/styles.css`, `js/ui.js`).
/// Un archivo por tema; todos forman una sola biblioteca (se importa solo `comunes.dart`).
part 'comunes/estructura.dart';
part 'comunes/piezas.dart';
part 'comunes/botones.dart';
part 'comunes/formularios.dart';
part 'comunes/avisos.dart';
