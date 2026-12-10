import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// Widget padrão para textos de ajuda em todo o app.
// Uso: TextoAjuda("Digite apenas os números do CPF.")
class TextoAjuda extends StatelessWidget {
  final String texto;

  const TextoAjuda(this.texto, {super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.info_outline,
          size: 13,
          color: Color(0xFF6B6B6B),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            texto,
            style: GoogleFonts.fredoka(
              color: const Color(0xFF6B6B6B),
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
      ],
    );
  }
}