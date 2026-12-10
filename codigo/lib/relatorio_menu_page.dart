import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'relatorio_detalhe_page.dart';

class RelatorioMenuPage extends StatelessWidget {
  const RelatorioMenuPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFD2D0D0),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, size: 28),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      "Relatórios",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.fredoka(
                        fontSize: 30,
                        fontWeight: FontWeight.w600,
                        color: Colors.black,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 32),

              _opcaoRelatorio(
                context: context,
                titulo: "Produtos mais vencidos",
                subtitulo: "Veja os produtos que mais venceram sem serem vendidos",
                pagina: const RelatorioDetalhePage(
                  titulo: "Produtos mais\nvencidos",
                  status: "vencido",
                  rotuloAba: "VENCIDOS",
                  corAba: Color(0xD9C62828),
                ),
              ),
              const Divider(color: Colors.black26, height: 32),

              _opcaoRelatorio(
                context: context,
                titulo: "Produtos próximos de vencimento",
                subtitulo: "Veja os produtos que vão vencer em breve",
                pagina: const RelatorioDetalhePage(
                  titulo: "Produtos próximos\nde vencimento",
                  status: "vencendo",
                  rotuloAba: "VENCENDO",
                  corAba: Color(0xD9EF9C0A),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _opcaoRelatorio({
    required BuildContext context,
    required String titulo,
    required String subtitulo,
    required Widget pagina,
  }) {
    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (context) => pagina),
        );
      },
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: GoogleFonts.fredoka(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitulo,
                  style: GoogleFonts.fredoka(
                    fontSize: 14,
                    color: Colors.black54,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: Colors.black54, size: 28),
        ],
      ),
    );
  }
}