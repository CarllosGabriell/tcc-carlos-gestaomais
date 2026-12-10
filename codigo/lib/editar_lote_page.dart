import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class EditarLotePage extends StatefulWidget {
  final Map<String, dynamic> lote;

  const EditarLotePage({super.key, required this.lote});

  @override
  State<EditarLotePage> createState() => _EditarLotePageState();
}

class _EditarLotePageState extends State<EditarLotePage> {
  final String _urlBase = "http://127.0.0.1:5000";

  late TextEditingController _quantidadeController;
  late TextEditingController _dataController;

  bool _salvando = false;
  String? _mensagemErro;

  @override
  void initState() {
    super.initState();
    _quantidadeController = TextEditingController(
      text: "${widget.lote["quantidade"]}",
    );

    // Converte a data que veio do backend (AAAA-MM-DD) para DD/MM/AAAA,
    // já preenchendo o campo de texto
    final dataIso = widget.lote["data_validade"] ?? "";
    final partes = dataIso.split("-");
    final dataInicial = partes.length == 3
        ? "${partes[2]}/${partes[1]}/${partes[0]}"
        : "";
    _dataController = TextEditingController(text: dataInicial);
  }

  Future<String?> _pegarToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString("token");
  }

  // Converte "DD/MM/AAAA" para "AAAA-MM-DD". Retorna null se inválida.
  String? _converterData(String textoDigitado) {
    final partes = textoDigitado.split("/");
    if (partes.length != 3) return null;

    final dia = int.tryParse(partes[0]);
    final mes = int.tryParse(partes[1]);
    final ano = int.tryParse(partes[2]);

    if (dia == null || mes == null || ano == null) return null;
    if (dia < 1 || dia > 31 || mes < 1 || mes > 12 || ano < 1000) return null;

    // Rejeita datas que não existem (ex.: 31/02/2026)
    final data = DateTime(ano, mes, dia);
    if (data.year != ano || data.month != mes || data.day != dia) return null;

    return "${ano.toString().padLeft(4, '0')}-"
        "${mes.toString().padLeft(2, '0')}-"
        "${dia.toString().padLeft(2, '0')}";
  }

  Future<void> _salvarEdicao() async {
    final dataFormatada = _converterData(_dataController.text);

    final quantidade = int.tryParse(_quantidadeController.text);

    if (dataFormatada == null || quantidade == null || quantidade < 0) {
      setState(() {
        _mensagemErro =
            "Preencha todos os campos corretamente (data: DD/MM/AAAA)";
      });
      return;
    }

    setState(() {
      _salvando = true;
      _mensagemErro = null;
    });

    try {
      final token = await _pegarToken();
      final idLote = widget.lote["id_lote"];
      final idProduto = widget.lote["id_produto"];

      final resposta = await http.put(
        Uri.parse("$_urlBase/lote/$idLote"),
        headers: {
          "Content-Type": "application/json",
          "Authorization": "Bearer $token",
        },
        body: jsonEncode({
          "data_validade": dataFormatada,
          "quantidade": quantidade,
          "id_produto": idProduto,
        }),
      );

      if (resposta.statusCode == 200) {
        if (mounted) Navigator.of(context).pop(true);
      } else {
        setState(() {
          _mensagemErro =
              "Não foi possível salvar as alterações (${resposta.statusCode})";
        });
      }
    } catch (_) {
      setState(() {
        _mensagemErro = "Não foi possível conectar ao servidor";
      });
    } finally {
      setState(() {
        _salvando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final nomeProduto = widget.lote["nome_produto"] ?? "Produto";

    return Scaffold(
      backgroundColor: const Color(0xFFD2D0D0),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          // Rola quando o teclado ocupa espaço (evita o aviso de overflow)
          child: SingleChildScrollView(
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
                      "Editar Lote",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.fredoka(
                        fontSize: 28,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 12),

              Text(
                nomeProduto,
                textAlign: TextAlign.center,
                style: GoogleFonts.fredoka(
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                  color: Colors.black54,
                ),
              ),
              const SizedBox(height: 32),

              Text(
                "Data de validade:",
                style: GoogleFonts.fredoka(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.8),
                  border: Border.all(color: Colors.black45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: TextField(
                  controller: _dataController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(8),
                    _MascaraData(),
                  ],
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 12),
                    hintText: "DD/MM/AAAA",
                  ),
                ),
              ),
              const SizedBox(height: 24),

              Text(
                "Quantidade:",
                style: GoogleFonts.fredoka(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.8),
                  border: Border.all(color: Colors.black45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: TextField(
                  controller: _quantidadeController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 12),
                  ),
                ),
              ),

              if (_mensagemErro != null) ...[
                const SizedBox(height: 16),
                Text(
                  _mensagemErro!,
                  style: GoogleFonts.fredoka(color: Colors.red),
                  textAlign: TextAlign.center,
                ),
              ],

              const SizedBox(height: 32),

              SizedBox(
                height: 45,
                child: ElevatedButton(
                  onPressed: _salvando ? null : _salvarEdicao,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF48A76B),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                      side: const BorderSide(color: Colors.black),
                    ),
                  ),
                  child: _salvando
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          "Salvar Alterações",
                          style: GoogleFonts.fredoka(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _quantidadeController.dispose();
    _dataController.dispose();
    super.dispose();
  }
}

class _MascaraData extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final apenasDigitos = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final buffer = StringBuffer();

    for (int i = 0; i < apenasDigitos.length; i++) {
      buffer.write(apenasDigitos[i]);
      if (i == 1 || i == 3) {
        if (i != apenasDigitos.length - 1) buffer.write('/');
      }
    }

    final textoFormatado = buffer.toString();
    return TextEditingValue(
      text: textoFormatado,
      selection: TextSelection.collapsed(offset: textoFormatado.length),
    );
  }
}
