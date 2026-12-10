import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'configuracoes_page.dart';
import 'relatorio_menu_page.dart';
import 'scanner_page.dart';
import 'sessao.dart';

class ProdutosPage extends StatefulWidget {
  const ProdutosPage({super.key});

  @override
  State<ProdutosPage> createState() => _ProdutosPageState();
}

class _ProdutosPageState extends State<ProdutosPage> {
  final String _urlBase = "http://127.0.0.1:5000";

  List<dynamic> _produtos = [];
  Map<int, String> _nomesCategoria = {};
  bool _carregando = true;
  String? _mensagemErro;

  // Texto digitado (ou lido pelo scanner) na busca por nome ou código
  final TextEditingController _buscaController = TextEditingController();
  String _filtro = "";

  // Produtos que combinam com a busca (nome ou código de barras)
  List<dynamic> get _produtosFiltrados {
    final termo = _filtro.toLowerCase();
    if (termo.isEmpty) return _produtos;
    return _produtos.where((p) {
      final nome = (p["nome_produto"] ?? "").toString().toLowerCase();
      final codigo = (p["codigo_barras"] ?? "").toString().toLowerCase();
      return nome.contains(termo) || codigo.contains(termo);
    }).toList();
  }

  // Abre o scanner e usa o código lido como termo de busca
  Future<void> _buscarPeloScanner() async {
    final codigo = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (context) => const ScannerPage()),
    );
    if (codigo == null || !mounted) return;
    _buscaController.text = codigo;
    setState(() => _filtro = codigo.trim());
  }

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<String?> _token() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString("token");
  }

  // Busca produtos e categorias (para mostrar o nome da categoria de cada um)
  Future<void> _carregar({bool mostrarSpinner = true}) async {
    if (mostrarSpinner) {
      setState(() {
        _carregando = true;
        _mensagemErro = null;
      });
    }

    try {
      final token = await _token();
      final headers = {"Authorization": "Bearer $token"};

      final respProdutos = await http
          .get(Uri.parse("$_urlBase/lista_produto"), headers: headers)
          .timeout(const Duration(seconds: 8));
      final respCategorias = await http
          .get(Uri.parse("$_urlBase/lista_categoria"), headers: headers)
          .timeout(const Duration(seconds: 8));

      if (!mounted) return;

      // Sessão vencida: vai para o login
      if (await sessaoExpirou(context, respProdutos.statusCode)) return;
      if (!mounted) return;

      if (respProdutos.statusCode == 200 && respCategorias.statusCode == 200) {
        final produtos =
            jsonDecode(utf8.decode(respProdutos.bodyBytes)) as List<dynamic>;
        final categorias =
            jsonDecode(utf8.decode(respCategorias.bodyBytes)) as List<dynamic>;
        setState(() {
          _produtos = produtos;
          _nomesCategoria = {
            for (final c in categorias)
              c["id_categoria"] as int: c["nome_categoria"] as String,
          };
          _mensagemErro = null;
        });
      } else {
        setState(() {
          _mensagemErro =
              "Não foi possível carregar os produtos (${respProdutos.statusCode})";
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _mensagemErro = "Não foi possível conectar ao servidor");
      }
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  void _aviso(String texto) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  // Pede confirmação antes de apagar: a exclusão remove o produto E todos os
  // lotes dele, e não tem volta.
  Future<void> _confirmarExclusao(Map<String, dynamic> produto) async {
    final nome = produto["nome_produto"] ?? "";

    final confirmou = await showDialog<bool>(
      context: context,
      builder: (contextDialogo) => AlertDialog(
        title: Text(
          "Excluir produto?",
          style: GoogleFonts.fredoka(fontWeight: FontWeight.w600),
        ),
        content: Text(
          '"$nome" e todos os lotes dele serão apagados definitivamente. '
          'Esta ação não pode ser desfeita.',
          style: GoogleFonts.fredoka(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(contextDialogo).pop(false),
            child: Text(
              "Cancelar",
              style: GoogleFonts.fredoka(color: Colors.black87),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(contextDialogo).pop(true),
            child: Text(
              "Excluir",
              style: GoogleFonts.fredoka(
                color: const Color(0xFFC62828),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmou == true) {
      await _excluir(produto);
    }
  }

  Future<void> _excluir(Map<String, dynamic> produto) async {
    final id = produto["id_produto"];

    try {
      final token = await _token();
      final resposta = await http
          .delete(
            Uri.parse("$_urlBase/produto/$id"),
            headers: {"Authorization": "Bearer $token"},
          )
          .timeout(const Duration(seconds: 8));

      if (!mounted) return;

      if (resposta.statusCode == 200) {
        // Só tira da tela depois que o servidor confirmou
        setState(() => _produtos.removeWhere((p) => p["id_produto"] == id));
        _aviso("Produto excluído");
      } else {
        final corpo = utf8.decode(resposta.bodyBytes);
        final resumo =
            corpo.length > 100 ? "${corpo.substring(0, 100)}..." : corpo;
        _aviso("Não foi possível excluir (${resposta.statusCode}): $resumo");
      }
    } catch (_) {
      if (mounted) _aviso("Não foi possível conectar ao servidor");
    }
  }

  // Mesma regra do cadastro: somente EAN-13 (13 dígitos + dígito verificador)
  bool _codigoBarrasValido(String codigo) {
    if (!RegExp(r'^\d+$').hasMatch(codigo)) return false;
    if (codigo.length != 13) return false; // somente EAN-13

    final digitos = codigo.split('').map(int.parse).toList();
    final verificador = digitos.removeLast();

    var soma = 0;
    for (var i = 0; i < digitos.length; i++) {
      final d = digitos[digitos.length - 1 - i];
      soma += d * (i % 2 == 0 ? 3 : 1);
    }
    return (10 - soma % 10) % 10 == verificador;
  }

  // Procura (sem diferenciar maiúsculas/minúsculas) uma categoria já existente
  int? _idDaCategoria(String nome) {
    final alvo = nome.trim().toLowerCase();
    for (final e in _nomesCategoria.entries) {
      if (e.value.trim().toLowerCase() == alvo) return e.key;
    }
    return null;
  }

  // Janela para editar nome, categoria e código de barras do produto
  Future<void> _abrirEdicao(Map<String, dynamic> produto) async {
    final nomeC = TextEditingController(text: produto["nome_produto"] ?? "");
    final categoriaC = TextEditingController(
      text: _nomesCategoria[produto["id_categoria"]] ?? "",
    );
    final codigoC = TextEditingController(
      text: (produto["codigo_barras"] ?? "").toString(),
    );
    String? erro;
    bool salvando = false;

    final salvou = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (contextDialogo) => StatefulBuilder(
        builder: (contextDialogo, setDialogo) {
          Future<void> salvar() async {
            final nome = nomeC.text.trim();
            final categoria = categoriaC.text.trim();
            final codigo = codigoC.text.trim();

            if (nome.isEmpty || categoria.isEmpty || codigo.isEmpty) {
              setDialogo(
                () => erro = "Preencha nome, categoria e código de barras",
              );
              return;
            }
            if (!_codigoBarrasValido(codigo)) {
              setDialogo(() => erro = "Código de barras inválido");
              return;
            }

            setDialogo(() {
              salvando = true;
              erro = null;
            });

            try {
              final token = await _token();
              final headers = {
                "Content-Type": "application/json",
                "Authorization": "Bearer $token",
              };

              // Categoria nova digitada: cria antes de salvar o produto
              int? idCategoria = _idDaCategoria(categoria);
              if (idCategoria == null) {
                final respCat = await http
                    .post(
                      Uri.parse("$_urlBase/cadastro_categoria"),
                      headers: headers,
                      body: jsonEncode({"nome_categoria": categoria}),
                    )
                    .timeout(const Duration(seconds: 8));
                if (respCat.statusCode != 200) {
                  setDialogo(() {
                    salvando = false;
                    erro =
                        "Não foi possível salvar a categoria (${respCat.statusCode})";
                  });
                  return;
                }
                final criada = jsonDecode(utf8.decode(respCat.bodyBytes));
                idCategoria = criada["id_categoria"] as int;
                if (mounted) {
                  setState(
                    () => _nomesCategoria[idCategoria!] =
                        criada["nome_categoria"] as String,
                  );
                }
              }

              final resposta = await http
                  .put(
                    Uri.parse("$_urlBase/produto/${produto["id_produto"]}"),
                    headers: headers,
                    body: jsonEncode({
                      "nome_produto": nome,
                      "codigo_barras": codigo,
                      "descricao": produto["descricao"],
                      "id_categoria": idCategoria,
                    }),
                  )
                  .timeout(const Duration(seconds: 8));

              if (resposta.statusCode == 200) {
                if (contextDialogo.mounted) {
                  Navigator.of(contextDialogo).pop(true);
                }
              } else {
                var detalhe = utf8.decode(resposta.bodyBytes).trim();
                if (detalhe.length > 80) detalhe = detalhe.substring(0, 80);
                setDialogo(() {
                  salvando = false;
                  erro =
                      "Não foi possível salvar (${resposta.statusCode}): $detalhe";
                });
              }
            } catch (_) {
              setDialogo(() {
                salvando = false;
                erro = "Não foi possível conectar ao servidor";
              });
            }
          }

          return AlertDialog(
            title: Text(
              "Editar produto",
              style: GoogleFonts.fredoka(fontWeight: FontWeight.w600),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nomeC,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [_PrimeiraMaiuscula()],
                    decoration: const InputDecoration(labelText: "Nome"),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: categoriaC,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(100),
                      _PrimeiraMaiuscula(),
                    ],
                    decoration: const InputDecoration(
                      labelText: "Categoria",
                      helperText: "Digite uma nova para criar",
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: codigoC,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(13),
                    ],
                    decoration: InputDecoration(
                      labelText: "Código de barras",
                      suffixIcon: IconButton(
                        tooltip: "Ler com a câmera",
                        icon: const Icon(Icons.qr_code_scanner),
                        onPressed: () async {
                          final lido =
                              await Navigator.of(contextDialogo).push<String>(
                            MaterialPageRoute(
                              builder: (context) => const ScannerPage(),
                            ),
                          );
                          if (lido != null) codigoC.text = lido.trim();
                        },
                      ),
                    ),
                  ),
                  if (erro != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      erro!,
                      style: GoogleFonts.fredoka(color: Colors.red),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed:
                    salvando ? null : () => Navigator.of(contextDialogo).pop(false),
                child: Text("Cancelar", style: GoogleFonts.fredoka()),
              ),
              TextButton(
                onPressed: salvando ? null : salvar,
                child: salvando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        "Salvar",
                        style: GoogleFonts.fredoka(
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF48A76B),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );

    if (salvou == true && mounted) {
      _aviso("Produto atualizado");
      _carregar(mostrarSpinner: false);
    }
  }

  Widget _cartaoProduto(Map<String, dynamic> produto) {
    final categoria = _nomesCategoria[produto["id_categoria"]] ?? "Sem categoria";
    final codigo = produto["codigo_barras"];
    final temCodigo = codigo != null && codigo.toString().isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF7D7C7C)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  produto["nome_produto"] ?? "",
                  style: GoogleFonts.fredoka(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "Categoria: $categoria",
                  style: GoogleFonts.fredoka(
                    fontSize: 14,
                    color: Colors.black87,
                  ),
                ),
                if (temCodigo)
                  Text(
                    "Código: $codigo",
                    style: GoogleFonts.fredoka(
                      fontSize: 14,
                      color: Colors.black54,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: "Editar produto",
            icon: const Icon(
              Icons.edit_outlined,
              color: Color(0xFF48A76B),
              size: 28,
            ),
            onPressed: () => _abrirEdicao(produto),
          ),
          IconButton(
            tooltip: "Excluir produto",
            icon: const Icon(
              Icons.delete_outline,
              color: Color(0xFFC62828),
              size: 28,
            ),
            onPressed: () => _confirmarExclusao(produto),
          ),
        ],
      ),
    );
  }

  Widget _corpo() {
    if (_carregando) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_mensagemErro != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _mensagemErro!,
                textAlign: TextAlign.center,
                style: GoogleFonts.fredoka(color: Colors.red, fontSize: 16),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _carregar,
                child: Text(
                  "Tentar de novo",
                  style: GoogleFonts.fredoka(
                    color: Colors.black,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final lista = _produtosFiltrados;

    return RefreshIndicator(
      onRefresh: () => _carregar(mostrarSpinner: false),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: lista.isEmpty
            ? [
                const SizedBox(height: 80),
                Center(
                  child: Text(
                    _filtro.isEmpty
                        ? "Nenhum produto cadastrado."
                        : 'Nenhum produto encontrado para "$_filtro".',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.fredoka(
                      fontSize: 16,
                      color: Colors.black54,
                    ),
                  ),
                ),
              ]
            : lista
                .map((p) => _cartaoProduto(p as Map<String, dynamic>))
                .toList(),
      ),
    );
  }

  // Troca a tela atual pela escolhida na barra inferior, sem empilhar telas
  void _irPara(Widget tela) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (context) => tela),
    );
  }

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

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFD2D0D0),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, size: 28),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      "Produtos",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.fredoka(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        color: Colors.black,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            // Campo de busca por nome ou código, com atalho para o scanner
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: TextField(
                controller: _buscaController,
                style: GoogleFonts.fredoka(),
                onChanged: (valor) => setState(() => _filtro = valor.trim()),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFFF5F5F5),
                  hintText: "Buscar por nome ou código",
                  hintStyle: GoogleFonts.fredoka(color: Colors.black45),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_filtro.isNotEmpty)
                        IconButton(
                          tooltip: "Limpar busca",
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _buscaController.clear();
                            setState(() => _filtro = "");
                          },
                        ),
                      IconButton(
                        tooltip: "Buscar pelo scanner",
                        icon: const Icon(Icons.qr_code_scanner),
                        onPressed: _buscarPeloScanner,
                      ),
                    ],
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFF7D7C7C)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFF7D7C7C)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Colors.black, width: 1.5),
                  ),
                ),
              ),
            ),
            Expanded(child: _corpo()),
          ],
        ),
      ),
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
            _itemMenu(
              Icons.home_outlined,
              "Início",
              onTap: () => Navigator.of(context).pop(),
            ),
            _itemMenu(Icons.inventory_2_outlined, "Produtos"),
            _itemMenu(
              Icons.bar_chart_outlined,
              "Relatório",
              onTap: () => _irPara(const RelatorioMenuPage()),
            ),
            _itemMenu(
              Icons.settings_outlined,
              "Config",
              onTap: () => _irPara(const ConfiguracoesPage()),
            ),
          ],
        ),
      ),
    );
  }
}

// Deixa a primeira letra sempre maiúscula
class _PrimeiraMaiuscula extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    final texto = novo.text;
    if (texto.isEmpty) return novo;
    final ajustado = texto[0].toUpperCase() + texto.substring(1);
    if (ajustado == texto) return novo;
    return novo.copyWith(text: ajustado);
  }
}