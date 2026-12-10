import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class RelatorioDetalhePage extends StatefulWidget {
  final String titulo; // ex: "Produtos mais vencidos"
  final String status; // ex: "vencido" ou "vencendo"
  final String rotuloAba; // ex: "VENCIDOS" ou "VENCENDO"
  final Color corAba;

  const RelatorioDetalhePage({
    super.key,
    required this.titulo,
    required this.status,
    required this.rotuloAba,
    required this.corAba,
  });

  @override
  State<RelatorioDetalhePage> createState() => _RelatorioDetalhePageState();
}

class _RelatorioDetalhePageState extends State<RelatorioDetalhePage> {
  final String _urlBase = "http://127.0.0.1:5000";

  bool _carregando = true;
  String? _mensagemErro;
  List<dynamic> _itens = [];

  // Cores que se alternam nas barras, na mesma ordem do Figma
  static const List<Color> _coresBarras = [
    Color(0xD9C62828), // vermelho
    Color(0xD9EF7C0A), // laranja
    Color(0xD90A15EF), // azul
    Color(0xD961BE10), // verde
    Color(0xD9FAFA00), // amarelo
  ];

  @override
  void initState() {
    super.initState();
    _buscarRelatorio();
  }

  Future<void> _buscarRelatorio() async {
    setState(() {
      _carregando = true;
      _mensagemErro = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString("token");

      final resposta = await http.get(
        Uri.parse("$_urlBase/relatorio?status=${widget.status}"),
        headers: {"Authorization": "Bearer $token"},
      );

      if (resposta.statusCode == 200) {
        setState(() {
          _itens = jsonDecode(utf8.decode(resposta.bodyBytes));
        });
      } else {
        setState(() {
          _mensagemErro = "Não foi possível carregar o relatório";
        });
      }
    } catch (_) {
      setState(() {
        _mensagemErro = "Não foi possível conectar ao servidor";
      });
    } finally {
      setState(() {
        _carregando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Maior quantidade da lista, usada para calcular a largura das barras
    final int maiorQuantidade = _itens.isEmpty
        ? 1
        : _itens
              .map<int>((item) => (item["quantidade_total"] as int))
              .reduce((a, b) => a > b ? a : b);

    return Scaffold(
      backgroundColor: const Color(0xFFD2D0D0),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, size: 28),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      widget.titulo,
                      style: GoogleFonts.fredoka(
                        fontSize: 30,
                        fontWeight: FontWeight.w600,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Aba com o status e a "faixa de data" (visual, fixo por enquanto)
              Row(
                children: [
                  Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: widget.corAba,
                      border: Border.all(color: Colors.black),
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x40000000),
                          offset: Offset(0, 4),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                    child: Text(
                      widget.rotuloAba,
                      style: GoogleFonts.fredoka(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              Expanded(
                child: _carregando
                    ? const Center(child: CircularProgressIndicator())
                    : _mensagemErro != null
                    ? Center(
                        child: Text(
                          _mensagemErro!,
                          style: GoogleFonts.fredoka(color: Colors.red),
                        ),
                      )
                    : _itens.isEmpty
                    ? Center(
                        child: Text(
                          "Nenhum produto encontrado",
                          style: GoogleFonts.fredoka(color: Colors.black54),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _itens.length,
                        itemBuilder: (context, indice) {
                          final item = _itens[indice];
                          final int quantidade = item["quantidade_total"];
                          final String nome = item["nome_produto"];
                          final cor =
                              _coresBarras[indice % _coresBarras.length];

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  nome,
                                  style: GoogleFonts.fredoka(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.black,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: LayoutBuilder(
                                        builder: (context, restricoes) {
                                          final larguraMaxima =
                                              restricoes.maxWidth;
                                          // Evita 0/0 (NaN) quando tudo é zero
                                          final proporcao = maiorQuantidade <= 0
                                              ? 0.0
                                              : quantidade / maiorQuantidade;
                                          // Align solta a largura: sem ele, o
                                          // Expanded força a barra a ocupar tudo
                                          return Align(
                                            alignment: Alignment.centerLeft,
                                            child: Container(
                                              height: 19,
                                              width: larguraMaxima * proporcao,
                                              decoration: BoxDecoration(
                                                color: cor,
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      "$quantidade",
                                      style: GoogleFonts.fredoka(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.black,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}