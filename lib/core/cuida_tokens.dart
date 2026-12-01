import 'package:flutter/material.dart';

/// Tokens visuais do módulo. Paleta da doc (9.1) num único arquivo, fácil de trocar
/// por outra (o guia do Figma usa verde-escuro).
class Cuida {
  static const primary = Color(0xFF1F6F5C);
  static const danger = Color(0xFFC62828);
  static const warn = Color(0xFFB26A00);
  static const ok = Color(0xFF2E7D32);
  static const ink = Color(0xFF16201C);
  static const inkSoft = Color(0xFF5B6B65);
  static const surface = Color(0xFFF6F8F7);
  static const watchBg = Color(0xFF000000);
}

/// Doc: formFactorOf() — menos de 260 px de largura é relógio.
enum FormFactor { watch, phone }

FormFactor formFactorOf(double width) => width < 260 ? FormFactor.watch : FormFactor.phone;
