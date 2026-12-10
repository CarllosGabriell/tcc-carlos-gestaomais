import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'scanner_page.dart';

class NovoProdutoPage extends StatefulWidget {
  const NovoProdutoPage({super.key});

  @override
  State<NovoProdutoPage> createState() => _NovoProdutoPageState();
}

class _NovoProdutoPageState extends State<NovoProdutoPage> {
  final String _urlBase = "http://127.0.0.1:5000";

  final TextEditingController _nomeController = TextEditingController();
  final TextEditingController _dataController = TextEditingController();
  final TextEditingController _quantidadeController = TextEditingController();

  List<dynamic> _categorias = [];

  // Controlador do campo de categoria (criado pelo Autocomplete). Guardamos a
  // referência para preencher o texto quando o produto é reconhecido no scanner.
  TextEditingController? _categoriaController;

  String? _codigoBarrasLido;

  // Se o código lido já pertence a um produto cadastrado, guardamos o id
  // para NÃO criar um produto duplicado: só criamos um novo lote.
  int? _idProdutoReconhecido;

  bool _salvando = false;
  String? _mensagemErro;

  @override
  void initState() {
    super.initState();
    _carregarCategorias();
  }

  Future<String?> _token() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString("token");
  }

  // Nome da categoria a partir do id (vazio se não achar)
  String _nomeDaCategoria(dynamic id) {
    for (final c in _categorias) {
      if (c["id_categoria"] == id) return c["nome_categoria"] as String;
    }
    return "";
  }

  // Procura uma categoria EXISTENTE com o nome digitado/escolhido no campo
  // (ignora maiúsculas e espaços nas pontas). Retorna null se o campo estiver
  // vazio ou se o nome não existir: nesse caso é uma categoria nova.
  int? _idDaCategoriaDigitada() {
    final texto = (_categoriaController?.text ?? "").trim().toLowerCase();
    if (texto.isEmpty) return null;

    for (final c in _categorias) {
      if ((c["nome_categoria"] as String).trim().toLowerCase() == texto) {
        return c["id_categoria"] as int;
      }
    }
    return null;
  }

  Future<void> _carregarCategorias() async {
    try {
      final token = await _token();
      final resposta = await http.get(
        Uri.parse("$_urlBase/lista_categoria"),
        headers: {"Authorization": "Bearer $token"},
      );
      if (resposta.statusCode == 200) {
        setState(() {
          _categorias = jsonDecode(utf8.decode(resposta.bodyBytes));
        });
      }
    } catch (_) {}
  }

  // Confere se o código é um EAN-8, UPC-A (12), EAN-13 ou GTIN-14 válido:
  // só dígitos, tamanho certo e dígito verificador correto. Uma leitura
  // incompleta falha nessa conta e é recusada.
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

  Future<void> _abrirScanner() async {
    final codigo = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (context) => const ScannerPage()),
    );
    if (codigo == null) return;

    // Leitura incompleta ou formato não suportado: não aceita, pede nova leitura
    if (!_codigoBarrasValido(codigo)) {
      if (mounted) {
        setState(() {
          _codigoBarrasLido = null;
          _idProdutoReconhecido = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Leitura inválida. Escaneie o código novamente."),
          ),
        );
      }
      return;
    }

    setState(() {
      _codigoBarrasLido = codigo;
      _idProdutoReconhecido = null; // novo scan: zera o reconhecimento anterior
    });
    await _buscarProdutoPorCodigo(codigo);
  }

  Future<void> _buscarProdutoPorCodigo(String codigo) async {
    try {
      final token = await _token();
      final resposta = await http.get(
        Uri.parse(
          "$_urlBase/produto_por_codigo/${Uri.encodeComponent(codigo)}",
        ),
        headers: {"Authorization": "Bearer $token"},
      );

      if (resposta.statusCode == 200) {
        final produto = jsonDecode(utf8.decode(resposta.bodyBytes));
        setState(() {
          _idProdutoReconhecido = produto["id_produto"];
          _nomeController.text = produto["nome_produto"] ?? "";
          _categoriaController?.text = _nomeDaCategoria(produto["id_categoria"]);
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Produto reconhecido! Só falta a validade."),
            ),
          );
        }
      }
      // 404 ou erro: produto novo, a pessoa preenche manualmente.
    } catch (_) {}
  }

  // DD/MM/AAAA -> AAAA-MM-DD
  String? _converterData(String texto) {
    final partes = texto.split("/");
    if (partes.length != 3 || partes[2].length != 4) return null;
    final d = int.tryParse(partes[0]);
    final m = int.tryParse(partes[1]);
    final a = int.tryParse(partes[2]);
    if (d == null || m == null || a == null) return null;
    final data = DateTime(a, m, d);
    if (data.day != d || data.month != m || data.year != a) return null;
    return "${partes[2]}-${partes[1]}-${partes[0]}";
  }

  Future<void> _salvarProduto() async {
    final nome = _nomeController.text.trim();
    final dataIso = _converterData(_dataController.text);
    final quantidade = int.tryParse(_quantidadeController.text);

    // A categoria é livre: o que a pessoa escreve vale. Se já existir, usamos
    // a existente; se não existir, ela é criada ao salvar.
    final categoriaTexto = (_categoriaController?.text ?? "").trim();

    // O código de barras é obrigatório: é ele que identifica o produto
    // (e, por consequência, a quais lotes ele pertence).
    if (_codigoBarrasLido == null) {
      setState(() {
        _mensagemErro =
            "Escaneie o código de barras do produto antes de salvar";
      });
      return;
    }

    if (nome.isEmpty ||
        (_idProdutoReconhecido == null && categoriaTexto.isEmpty) ||
        dataIso == null ||
        quantidade == null ||
        quantidade <= 0) {
      setState(() {
        _mensagemErro = "Preencha nome, categoria, validade e quantidade";
      });
      return;
    }

    setState(() {
      _salvando = true;
      _mensagemErro = null;
    });

    try {
      final token = await _token();
      final headers = {
        "Content-Type": "application/json",
        "Authorization": "Bearer $token",
      };

      int idProduto;

      if (_idProdutoReconhecido != null) {
        // Produto já existe: reaproveita o id e cria só o lote
        idProduto = _idProdutoReconhecido!;
      } else {
        // Categoria: usa a existente com esse nome ou cria uma nova
        int? idCategoria = _idDaCategoriaDigitada();
        if (idCategoria == null) {
          final respCategoria = await http.post(
            Uri.parse("$_urlBase/cadastro_categoria"),
            headers: headers,
            body: jsonEncode({"nome_categoria": categoriaTexto}),
          );
          if (respCategoria.statusCode != 200) {
            setState(
              () => _mensagemErro =
                  "Não foi possível salvar a categoria (${respCategoria.statusCode})",
            );
            return;
          }
          final categoriaCriada = jsonDecode(
            utf8.decode(respCategoria.bodyBytes),
          );
          idCategoria = categoriaCriada["id_categoria"] as int;
          // Mantém a lista local em dia para as próximas sugestões
          setState(() => _categorias = [..._categorias, categoriaCriada]);
        }

        final respProduto = await http.post(
          Uri.parse("$_urlBase/cadastro_produto"),
          headers: headers,
          body: jsonEncode({
            "nome_produto": nome,
            "id_categoria": idCategoria,
            "codigo_barras": _codigoBarrasLido,
          }),
        );
        if (respProduto.statusCode != 200) {
          // Mostra o código HTTP e o início da resposta para facilitar o diagnóstico
          final corpo = utf8.decode(respProduto.bodyBytes);
          final resumo =
              corpo.length > 120 ? "${corpo.substring(0, 120)}..." : corpo;
          setState(
            () => _mensagemErro =
                "Não foi possível salvar o produto (${respProduto.statusCode}): $resumo",
          );
          return;
        }
        final produtoCriado = jsonDecode(utf8.decode(respProduto.bodyBytes));
        idProduto = produtoCriado["id_produto"];
      }

      final respLote = await http.post(
        Uri.parse("$_urlBase/cadastro_lote"),
        headers: headers,
        body: jsonEncode({
          "data_validade": dataIso,
          "quantidade": quantidade,
          "id_produto": idProduto,
        }),
      );

      if (respLote.statusCode == 200) {
        if (mounted) Navigator.of(context).pop(true);
      } else {
        setState(() => _mensagemErro = "Não foi possível salvar o lote");
      }
    } catch (_) {
      setState(() => _mensagemErro = "Não foi possível conectar ao servidor");
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  // Campo claro com borda cinza, como no Figma
  InputDecoration _decoracao() {
    return InputDecoration(
      isDense: true,
      filled: true,
      fillColor: const Color(0xFFF5F5F5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFFB0B0B0)),
      ),
    );
  }

  // Rótulo em negrito acima de cada campo ("Nome do Produto:")
  Widget _rotulo(String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        texto,
        style: GoogleFonts.fredoka(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: Colors.black,
        ),
      ),
    );
  }

  // Texto branco com contorno preto (mesmo estilo da Home)
  Widget _textoContornado(String texto, {required double fontSize}) {
    return Stack(
      alignment: Alignment.center,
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

  // Botão verde com borda preta e sombra (Escanear / Salvar)
  Widget _botaoVerde({
    required VoidCallback? onTap,
    required Widget child,
    double altura = 44,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(15),
      child: Container(
        height: altura,
        decoration: BoxDecoration(
          color: const Color(0xFF48A76B),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.black),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              offset: Offset(0, 4),
              blurRadius: 4,
            ),
          ],
        ),
        child: child,
      ),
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
  Widget build(BuildContext context) {
    final bool reconhecido = _idProdutoReconhecido != null;

    return Scaffold(
      backgroundColor: const Color(0xFFD2D0D0),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Título com seta de voltar
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, size: 28),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      "Novo Produto",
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
              const SizedBox(height: 28),

              // Botão Escanear código
              _botaoVerde(
                onTap: _abrirScanner,
                altura: 46,
                child: Row(
                  children: [
                    const SizedBox(width: 12),
                    const Icon(
                      Icons.qr_code_scanner,
                      color: Colors.white,
                      size: 28,
                    ),
                    Expanded(
                      child: Center(
                        child: _textoContornado(
                          "Escanear código",
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      color: Colors.white,
                      size: 32,
                    ),
                    const SizedBox(width: 6),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _codigoBarrasLido != null
                    ? "Código lido: $_codigoBarrasLido"
                    : "Obrigatório: escaneie o código de barras",
                textAlign: TextAlign.center,
                style: GoogleFonts.fredoka(
                  color: _codigoBarrasLido != null
                      ? Colors.black54
                      : const Color(0xFFC62828),
                ),
              ),
              const SizedBox(height: 28),

              _rotulo("Nome do Produto:"),
              TextField(
                controller: _nomeController,
                readOnly: reconhecido,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [_PrimeiraMaiuscula()],
                style: GoogleFonts.fredoka(),
                decoration: _decoracao(),
              ),
              const SizedBox(height: 24),

              _rotulo("Categoria:"),
              // Campo de categoria: ao tocar mostra TODAS as categorias; ao
              // digitar, filtra a lista pelo que foi escrito.
              Autocomplete<Map<String, dynamic>>(
                displayStringForOption: (c) => c["nome_categoria"] as String,
                optionsBuilder: (TextEditingValue valor) {
                  final todas = _categorias.cast<Map<String, dynamic>>();
                  final termo = valor.text.trim().toLowerCase();
                  if (termo.isEmpty) return todas;
                  return todas.where(
                    (c) => (c["nome_categoria"] as String)
                        .toLowerCase()
                        .contains(termo),
                  );
                },
                fieldViewBuilder:
                    (context, controller, focusNode, onFieldSubmitted) {
                  _categoriaController = controller;
                  return TextField(
                    controller: controller,
                    focusNode: focusNode,
                    enabled: !reconhecido,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(100),
                      _PrimeiraMaiuscula(),
                    ],
                    style: GoogleFonts.fredoka(),
                    decoration: _decoracao().copyWith(
                      hintText: "Digite ou escolha",
                      suffixIcon: const Icon(
                        Icons.keyboard_arrow_down,
                        color: Colors.black,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),

              _rotulo("Data de validade:"),
              TextField(
                controller: _dataController,
                keyboardType: TextInputType.number,
                style: GoogleFonts.fredoka(),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  _MascaraData(),
                ],
                decoration: _decoracao().copyWith(hintText: "DD/MM/AAAA"),
              ),
              const SizedBox(height: 24),

              _rotulo("Quantidade:"),
              TextField(
                controller: _quantidadeController,
                keyboardType: TextInputType.number,
                style: GoogleFonts.fredoka(),
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: _decoracao(),
              ),

              if (_mensagemErro != null) ...[
                const SizedBox(height: 16),
                Text(
                  _mensagemErro!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.fredoka(color: Colors.red),
                ),
              ],
              const SizedBox(height: 28),

              // Botão Salvar Produto
              _botaoVerde(
                onTap: _salvando ? null : _salvarProduto,
                altura: 40,
                child: Center(
                  child: _salvando
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : _textoContornado("Salvar Produto", fontSize: 18),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),

      // Barra inferior igual às outras telas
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
            _itemMenu(Icons.bar_chart_outlined, "Relatório"),
            _itemMenu(Icons.settings_outlined, "Config"),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _dataController.dispose();
    _quantidadeController.dispose();
    super.dispose();
  }
}

// Deixa a primeira letra sempre maiúscula (ex.: "creme de leite" vira
// "Creme de leite"), mesmo que o teclado não faça isso sozinho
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

// Máscara DD/MM/AAAA (recebe só dígitos)
class _MascaraData extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    final d = novo.text;
    final b = StringBuffer();
    for (int i = 0; i < d.length && i < 8; i++) {
      if (i == 2 || i == 4) b.write("/");
      b.write(d[i]);
    }
    final texto = b.toString();
    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}