import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'lista_lotes_page.dart';
import 'novo_produto_page.dart';
import 'produtos_page.dart';
import 'relatorio_menu_page.dart';
import 'configuracoes_page.dart';
import 'notificacoes.dart';
import 'sessao.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _nome = "";

  final String _urlBase = "http://127.0.0.1:5000";

  // Resumo para o aviso da tela inicial (null = ainda não carregou)
  int? _vencidos;
  int? _vencendo;
  int _diasAlerta = 30;

  @override
  void initState() {
    super.initState();
    _carregarNome();
    _carregarAlertas();
  }

  // Pergunta ao servidor só os totais (não baixa a lista de lotes)
  Future<void> _carregarAlertas() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString("token");

      final resposta = await http.get(
        Uri.parse("$_urlBase/contagem_lotes"),
        headers: {"Authorization": "Bearer $token"},
      ).timeout(const Duration(seconds: 8));

      if (!mounted) return;
      if (await sessaoExpirou(context, resposta.statusCode)) return;
      if (resposta.statusCode != 200 || !mounted) return;

      final dados = jsonDecode(utf8.decode(resposta.bodyBytes));
      setState(() {
        _vencidos = dados["vencidos"] ?? 0;
        _vencendo = dados["vencendo"] ?? 0;
        _diasAlerta = dados["dias_alerta"] ?? 30;
      });

      // Pede a permissão (só aparece na primeira vez) e reagenda o lembrete
      await Notificacoes.pedirPermissao();
      await Notificacoes.atualizarLembrete(
        vencidos: _vencidos ?? 0,
        vencendo: _vencendo ?? 0,
        diasAlerta: _diasAlerta,
      );
    } catch (_) {
      // Sem conexão: a tela funciona normalmente, só sem o aviso
    }
  }

  // Faixa de aviso: aparece só quando há lote vencido ou vencendo
  Widget _faixaAlerta() {
    final vencidos = _vencidos ?? 0;
    final vencendo = _vencendo ?? 0;
    if (vencidos == 0 && vencendo == 0) return const SizedBox.shrink();

    final partes = <String>[];
    if (vencidos > 0) {
      partes.add(vencidos == 1 ? "1 lote vencido" : "$vencidos lotes vencidos");
    }
    if (vencendo > 0) {
      partes.add(
        vencendo == 1
            ? "1 lote vence em até $_diasAlerta dias"
            : "$vencendo lotes vencem em até $_diasAlerta dias",
      );
    }

    final critico = vencidos > 0;
    return InkWell(
      onTap: () => _abrirLista(context, critico ? "vencido" : "vencendo"),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: critico ? const Color(0xFFF8D7D7) : const Color(0xFFFFF3C4),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: critico ? const Color(0xFFC62828) : const Color(0xFFB8860B),
            width: 2,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: critico ? const Color(0xFFC62828) : const Color(0xFFB8860B),
              size: 28,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                "Atenção: ${partes.join(" e ")}",
                style: GoogleFonts.fredoka(fontSize: 15, color: Colors.black87),
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.black54),
          ],
        ),
      ),
    );
  }

  // Lê o nome guardado no login
  Future<void> _carregarNome() async {
    final prefs = await SharedPreferences.getInstance();
    final nome = prefs.getString("nome") ?? "";
    if (mounted) setState(() => _nome = nome);
  }

  // "Olá, Maria" (só o primeiro nome); sem nome guardado, só "Olá"
  String _saudacao() {
    final partes = _nome.trim().split(RegExp(r'\s+'));
    final primeiro = partes.first;
    return primeiro.isEmpty ? "Olá" : "Olá, $primeiro";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFD2D0D0),
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  Center(
                    child: _textoContornado(
                      _saudacao(),
                      fontSize: 32,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Center(
                    child: Text(
                      "Seu estoque :",
                      style: GoogleFonts.fredoka(
                        color: Colors.black,
                        fontSize: 24,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _faixaAlerta(),
                  SizedBox(
                    height: (_vencidos ?? 0) + (_vencendo ?? 0) > 0 ? 24 : 60,
                  ),

                  _cardEstoque(
                    texto: "Produtos válidos",
                    cor: const Color(0xFF48A76B),
                    onTap: () => _abrirLista(context, "válido"),
                  ),
                  const SizedBox(height: 28),
                  _cardEstoque(
                    texto: "Vencendo",
                    cor: const Color(0xD9FFD700),
                    onTap: () => _abrirLista(context, "vencendo"),
                  ),
                  const SizedBox(height: 28),
                  _cardEstoque(
                    texto: "Vencidos",
                    cor: const Color(0xD9C62828),
                    onTap: () => _abrirLista(context, "vencido"),
                  ),
                ],
              ),
            ),

            // Botão flutuante "+"
            Positioned(
              right: 20,
              bottom: 110,
              child: FloatingActionButton(
                backgroundColor: const Color(0xFF48A76B),
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const NovoProdutoPage(),
                    ),
                  );
                  _carregarAlertas();
                },
                child: const Icon(Icons.add, color: Colors.white, size: 32),
              ),
            ),
          ],
        ),
      ),

      // Barra inferior com os 4 itens de navegação
      bottomNavigationBar: Container(
        height: 87,
        decoration: BoxDecoration(
          color: const Color(0xFFD2D0D0),
          border: Border.all(color: const Color(0x78000000)),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(15),
            topRight: Radius.circular(15),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _itemMenu(Icons.home_outlined, "Início"),
            _itemMenu(
              Icons.inventory_2_outlined,
              "Produtos",
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const ProdutosPage(),
                  ),
                );
                _carregarAlertas();
              },
            ),
            _itemMenu(
              Icons.bar_chart_outlined,
              "Relatório",
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const RelatorioMenuPage(),
                  ),
                );
              },
            ),
            _itemMenu(
              Icons.settings_outlined,
              "Config",
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const ConfiguracoesPage(),
                  ),
                );
                // O limite do alerta pode ter mudado em Config
                _carregarAlertas();
              },
            ),
          ],
        ),
      ),
    );
  }

  // Abre a tela de listagem, já filtrada pelo status escolhido
  // e atualiza o aviso ao voltar (um lote pode ter sido excluído ou editado)
  Future<void> _abrirLista(BuildContext context, String status) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => ListaLotesPage(statusInicial: status),
      ),
    );
    _carregarAlertas();
  }

  // Texto com contorno preto (efeito "desenho animado"), igual ao Figma.
  // Funciona empilhando 2 textos: um só com o contorno (stroke) por baixo,
  // e outro preenchido de branco por cima.
  Widget _textoContornado(String texto, {required double fontSize}) {
    return Stack(
      children: [
        Text(
          texto,
          style: GoogleFonts.fredoka(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..color = Colors.black,
          ),
        ),
        Text(
          texto,
          style: GoogleFonts.fredoka(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ],
    );
  }

  // Um card colorido e clicável (Produtos válidos / Vencendo / Vencidos)
  Widget _cardEstoque({
    required String texto,
    required Color cor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(15),
      child: Container(
        height: 90,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: cor,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.black, width: 3),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              offset: Offset(0, 4),
              blurRadius: 4,
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _textoContornado(texto, fontSize: 26),
            const Icon(Icons.chevron_right, color: Colors.white, size: 32),
          ],
        ),
      ),
    );
  }

  // Um item da barra de navegação inferior (ícone + texto embaixo)
  Widget _itemMenu(IconData icone, String texto, {VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icone, color: const Color(0xFF333333), size: 28),
            const SizedBox(height: 4),
            Text(
              texto,
              style: GoogleFonts.fredoka(
                color: const Color(0xFF333333),
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}