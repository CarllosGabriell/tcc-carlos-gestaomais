import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'configuracoes_page.dart';
import 'editar_lote_page.dart';
import 'produtos_page.dart';
import 'relatorio_menu_page.dart';
import 'scanner_page.dart';
import 'sessao.dart';

class ListaLotesPage extends StatefulWidget {
  final String? statusInicial;

  const ListaLotesPage({super.key, this.statusInicial});

  @override
  State<ListaLotesPage> createState() => _ListaLotesPageState();
}

class _ListaLotesPageState extends State<ListaLotesPage> {
  final String _urlBase = "http://127.0.0.1:5000";

  String? _statusSelecionado;
  bool _carregando = true;
  String? _mensagemErro;
  List<dynamic> _lotes = [];

  // Filtro adicional por mês (aplicado sobre os dados já carregados)
  int? _mesFiltro; // 1 a 12

  // Busca por nome do produto ou código de barras (digitado ou lido no scanner)
  final TextEditingController _buscaController = TextEditingController();
  String _busca = "";

  static const List<String> _nomesMeses = [
    "Janeiro",
    "Fevereiro",
    "Março",
    "Abril",
    "Maio",
    "Junho",
    "Julho",
    "Agosto",
    "Setembro",
    "Outubro",
    "Novembro",
    "Dezembro",
  ];

  @override
  void initState() {
    super.initState();
    _statusSelecionado = widget.statusInicial;
    _buscarLotes();
  }

  Future<String?> _pegarToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString("token");
  }

  // Abre o scanner e usa o código lido como termo de busca
  Future<void> _buscarPeloScanner() async {
    final codigo = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (context) => const ScannerPage()),
    );
    if (codigo == null || !mounted) return;
    _buscaController.text = codigo;
    setState(() => _busca = codigo.trim());
  }

  // Pergunta confirmação e, se aceito, exclui o lote no backend
  Future<void> _excluirLote(int idLote) async {
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Excluir lote"),
        content: const Text("Tem certeza que deseja excluir este lote?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text("Cancelar"),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text("Excluir", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmou != true) return;

    try {
      final token = await _pegarToken();
      final resposta = await http.delete(
        Uri.parse("$_urlBase/lote/$idLote"),
        headers: {"Authorization": "Bearer $token"},
      );

      if (resposta.statusCode == 200) {
        // Recarrega a lista para refletir a exclusão
        _buscarLotes();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Não foi possível excluir")),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Não foi possível conectar ao servidor"),
          ),
        );
      }
    }
  }

  // Abre a tela de edição e, se salvo com sucesso, recarrega a lista
  Future<void> _editarLote(Map<String, dynamic> lote) async {
    final resultado = await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (context) => EditarLotePage(lote: lote)));
    if (resultado == true) {
      _buscarLotes();
    }
  }

  Future<void> _buscarLotes() async {
    setState(() {
      _carregando = true;
      _mensagemErro = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString("token");

      final query = _statusSelecionado != null
          ? "?status=${Uri.encodeComponent(_statusSelecionado!)}"
          : "";

      final resposta = await http.get(
        Uri.parse("$_urlBase/lista_lote$query"),
        headers: {"Authorization": "Bearer $token"},
      );

      // Sessão vencida: vai para o login
      if (await sessaoExpirou(context, resposta.statusCode)) return;

      if (resposta.statusCode == 200) {
        setState(() {
          _lotes = jsonDecode(utf8.decode(resposta.bodyBytes));
        });
      } else {
        setState(() {
          _mensagemErro = "Não foi possível carregar os produtos";
        });
      }
    } catch (erro) {
      if (mounted) {
        setState(() {
          _mensagemErro = "Não foi possível conectar ao servidor";
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _carregando = false;
        });
      }
    }
  }

  Color _corPorStatus(String status) {
    switch (status) {
      case "vencido":
        return const Color(0xFFDA0000);
      case "vencendo":
        return const Color(0xFFFFD700);
      default:
        return const Color(0xFF48A76B);
    }
  }

  // Lista final exibida: aplica o filtro de mês e a busca (nome ou código de
  // barras) sobre os lotes já buscados do backend
  List<dynamic> get _lotesFiltrados {
    final termo = _busca.toLowerCase();

    return _lotes.where((lote) {
      // Filtro por mês
      if (_mesFiltro != null) {
        final String data = lote["data_validade"] ?? "";
        final partes = data.split("-");
        if (partes.length < 2) return false;
        if (int.tryParse(partes[1]) != _mesFiltro) return false;
      }

      // Busca por nome do produto ou código de barras
      if (termo.isNotEmpty) {
        final nome = (lote["nome_produto"] ?? "").toString().toLowerCase();
        final codigo = (lote["codigo_barras"] ?? "").toString().toLowerCase();
        if (!nome.contains(termo) && !codigo.contains(termo)) return false;
      }

      return true;
    }).toList();
  }

  // Abre o painel de filtro por mês, no visual da tela "Filtro" do Figma
  Future<void> _abrirFiltro() async {
    int? mesTemporario = _mesFiltro;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Filtros",
                    style: GoogleFonts.fredoka(
                      fontSize: 23,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    "Data de vencimento",
                    style: GoogleFonts.fredoka(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Abas "Período" / "Mês" (só "Mês" é funcional por enquanto)
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(
                              color: Colors.black.withOpacity(0.5),
                            ),
                            borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(8),
                            ),
                          ),
                          child: Text(
                            "Período",
                            style: GoogleFonts.fredoka(
                              fontSize: 18,
                              fontWeight: FontWeight.w500,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Container(
                          height: 40,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: Color(0xFF48A76B),
                            borderRadius: BorderRadius.horizontal(
                              right: Radius.circular(8),
                            ),
                          ),
                          child: Text(
                            "Mês",
                            style: GoogleFonts.fredoka(
                              fontSize: 18,
                              fontWeight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  Text(
                    "Mês",
                    style: GoogleFonts.fredoka(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Dropdown com ícone de calendário, igual ao Figma
                  Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Colors.black),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.calendar_month_outlined,
                          size: 22,
                          color: Colors.black,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<int>(
                              isExpanded: true,
                              value: mesTemporario,
                              hint: Text(
                                "Selecione",
                                style: GoogleFonts.fredoka(fontSize: 16),
                              ),
                              items: List.generate(12, (indice) {
                                final numeroMes = indice + 1;
                                return DropdownMenuItem<int>(
                                  value: numeroMes,
                                  child: Text(
                                    _nomesMeses[indice],
                                    style: GoogleFonts.fredoka(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                );
                              }),
                              onChanged: (valor) {
                                setModalState(() {
                                  mesTemporario = valor;
                                });
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 260), // "respiro", como no Figma
                  // Botões finais
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 40,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.black),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                            onPressed: () {
                              setModalState(() {
                                mesTemporario = null;
                              });
                            },
                            child: Text(
                              "Limpar filtros",
                              style: GoogleFonts.fredoka(
                                fontSize: 18,
                                fontWeight: FontWeight.w500,
                                color: Colors.black,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: SizedBox(
                          height: 40,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF48A76B),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                                side: const BorderSide(color: Colors.black),
                              ),
                            ),
                            onPressed: () {
                              setState(() {
                                _mesFiltro = mesTemporario;
                              });
                              Navigator.of(context).pop();
                            },
                            child: Text(
                              "Aplicar filtros",
                              style: GoogleFonts.fredoka(
                                fontSize: 18,
                                fontWeight: FontWeight.w500,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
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
            const SizedBox(height: 12),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 45,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(25),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x40000000),
                            offset: Offset(0, 4),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.search, color: Colors.black45),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _buscaController,
                              onChanged: (valor) =>
                                  setState(() => _busca = valor.trim()),
                              style: GoogleFonts.fredoka(
                                color: Colors.black,
                                fontSize: 15,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                border: InputBorder.none,
                                hintText: "Buscar produtos...",
                                hintStyle: GoogleFonts.fredoka(
                                  color: Colors.black45,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                          // Limpar busca (aparece só quando há texto)
                          if (_busca.isNotEmpty)
                            InkWell(
                              onTap: () {
                                _buscaController.clear();
                                setState(() => _busca = "");
                              },
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 6),
                                child: Icon(Icons.close, color: Colors.black54),
                              ),
                            ),
                          // Buscar lendo o código de barras com a câmera
                          InkWell(
                            onTap: _buscarPeloScanner,
                            child: const Padding(
                              padding: EdgeInsets.only(left: 6),
                              child: Icon(
                                Icons.qr_code_scanner,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: _abrirFiltro,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 45,
                          height: 45,
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.black, width: 2),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.filter_alt_outlined,
                            color: Colors.black,
                          ),
                        ),
                        // Bolinha "1": há um filtro aplicado
                        if (_mesFiltro != null)
                          Positioned(
                            right: -6,
                            top: -6,
                            child: Container(
                              width: 20,
                              height: 20,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                color: Color(0xFF48A76B),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                "1",
                                style: GoogleFonts.fredoka(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _abaFiltro("TODOS", null),
                _abaFiltro("VENCENDO", "vencendo"),
                _abaFiltro("VENCIDOS", "vencido"),
              ],
            ),
            const SizedBox(height: 12),

            // Faixa "Filtros aplicados" (só aparece quando há filtro de mês)
            if (_mesFiltro != null)
              Padding(
                padding: const EdgeInsets.only(left: 16, right: 16, bottom: 12),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFCFE8D8),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.filter_alt_outlined,
                        size: 18,
                        color: Color(0xFF075524),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          "Filtros aplicados: ${_nomesMeses[_mesFiltro! - 1]}",
                          style: GoogleFonts.fredoka(
                            fontSize: 14,
                            color: const Color(0xFF075524),
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() => _mesFiltro = null),
                        child: Text(
                          "Limpar",
                          style: GoogleFonts.fredoka(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF075524),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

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
                  : _lotesFiltrados.isEmpty
                  ? Center(
                      child: Text(
                        "Nenhum produto encontrado",
                        style: GoogleFonts.fredoka(color: Colors.black54),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _lotesFiltrados.length,
                      itemBuilder: (context, indice) {
                        final lote = _lotesFiltrados[indice];
                        return _itemLote(lote);
                      },
                    ),
            ),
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
            _itemMenu(
              Icons.inventory_2_outlined,
              "Produtos",
              onTap: () => _irPara(const ProdutosPage()),
            ),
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

  Widget _abaFiltro(String texto, String? status) {
    final bool ativo = _statusSelecionado == status;

    Color corBase;
    switch (status) {
      case "vencendo":
        corBase = const Color(0xFFFFD700);
        break;
      case "vencido":
        corBase = const Color(0xFFC62828);
        break;
      default:
        corBase = const Color(0xFF48A76B);
    }

    final Color corFundo = ativo ? corBase : corBase.withOpacity(0.35);

    return InkWell(
      onTap: () {
        setState(() {
          _statusSelecionado = status;
        });
        _buscarLotes();
      },
      child: Container(
        width: 110,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: corFundo,
          border: Border.all(color: Colors.black, width: ativo ? 2 : 1),
          borderRadius: BorderRadius.circular(6),
          boxShadow: ativo
              ? const [
                  BoxShadow(
                    color: Color(0x40000000),
                    offset: Offset(0, 4),
                    blurRadius: 4,
                  ),
                ]
              : null,
        ),
        child: _textoContornado(texto, fontSize: 14),
      ),
    );
  }

  Widget _textoContornado(
    String texto, {
    required double fontSize,
    Color corPreenchimento = Colors.white,
  }) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Text(
          texto,
          style: GoogleFonts.fredoka(
            fontSize: fontSize,
            fontWeight: FontWeight.bold,
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = Colors.black,
          ),
        ),
        Text(
          texto,
          style: GoogleFonts.fredoka(
            fontSize: fontSize,
            fontWeight: FontWeight.bold,
            color: corPreenchimento,
          ),
        ),
      ],
    );
  }

  Widget _itemLote(Map<String, dynamic> lote) {
    final String status = lote["status"];
    final String nomeProduto = lote["nome_produto"] ?? "Produto";
    final String dataValidade = lote["data_validade"] ?? "";
    final int quantidade = lote["quantidade"] ?? 0;
    final String cadastradoEm = _formatarDataHora(lote["data_cadastro"]);

    return Container(
      // Altura mínima (não fixa): cresce se o texto precisar de mais espaço,
      // em vez de estourar com a tarja de "overflowed"
      constraints: const BoxConstraints(minHeight: 96),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.black)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  nomeProduto,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.fredoka(
                    color: Colors.black,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                _textoContornado(
                  _formatarData(dataValidade),
                  fontSize: 14,
                  corPreenchimento: _corPorStatus(status),
                ),
                if (cadastradoEm.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    "Cadastrado em $cadastradoEm",
                    style: GoogleFonts.fredoka(
                      fontSize: 12,
                      color: Colors.black54,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Column(
            children: [
              Text(
                "Unid:",
                style: GoogleFonts.fredoka(fontSize: 13, color: Colors.black),
              ),
              Text(
                "$quantidade",
                style: GoogleFonts.fredoka(
                  fontSize: 18,
                  color: Colors.black,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _botaoPequeno(
                "Editar",
                const Color(0xFF48A76B),
                () => _editarLote(lote),
              ),
              const SizedBox(height: 6),
              _botaoPequeno(
                "Excluir",
                const Color(0xCCDA0000),
                () => _excluirLote(lote["id_lote"]),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _botaoPequeno(String texto, Color cor, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 63,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cor,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          texto,
          style: GoogleFonts.fredoka(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  // "2026-11-05T19:45:10.123" -> "05/11/2026 19:45"
  // O banco devolve o horário sem indicar o fuso, e ele já vem no horário
  // local do servidor (Brasília). Por isso o texto é usado como está.
  // Se algum dia vier com fuso explícito (Z ou +00:00), converte para o
  // horário do celular.
  String _formatarDataHora(dynamic valor) {
    if (valor == null) return "";
    try {
      final texto = valor.toString();
      final temFuso =
          texto.endsWith("Z") || RegExp(r'[+-]\d\d:\d\d$').hasMatch(texto);
      var d = DateTime.parse(texto);
      if (temFuso) d = d.toLocal();
      String dois(int n) => n.toString().padLeft(2, "0");
      return "${dois(d.day)}/${dois(d.month)}/${d.year} ${dois(d.hour)}:${dois(d.minute)}";
    } catch (_) {
      return "";
    }
  }

  String _formatarData(String dataIso) {
    try {
      final partes = dataIso.split("-");
      return "${partes[2]}/${partes[1]}/${partes[0]}";
    } catch (_) {
      return dataIso;
    }
  }

  // Troca a tela atual pela escolhida na barra inferior, sem empilhar telas:
  // o botão de voltar continua levando direto para o Início.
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
}