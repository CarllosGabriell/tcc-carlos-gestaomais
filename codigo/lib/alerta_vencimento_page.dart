import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AlertaVencimentoPage extends StatefulWidget {
  const AlertaVencimentoPage({super.key});

  @override
  State<AlertaVencimentoPage> createState() => _AlertaVencimentoPageState();
}

class _AlertaVencimentoPageState extends State<AlertaVencimentoPage> {
  final String _urlBase = "http://127.0.0.1:5000";
  final TextEditingController _personalizadoController =
      TextEditingController();

  int? _diasSelecionados;
  bool _carregando = true;
  bool _salvando = false;
  String? _mensagemErro;

  static const List<int> _opcoesSugeridas = [7, 15, 30];

  @override
  void initState() {
    super.initState();
    _buscarConfiguracaoAtual();
  }

  Future<String?> _pegarToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString("token");
  }

  Future<void> _buscarConfiguracaoAtual() async {
    try {
      final token = await _pegarToken();
      final resposta = await http.get(
        Uri.parse("$_urlBase/configuracao"),
        headers: {"Authorization": "Bearer $token"},
      );

      if (resposta.statusCode == 200) {
        final dados = jsonDecode(utf8.decode(resposta.bodyBytes));
        setState(() {
          _diasSelecionados = dados["dias_alerta"];
          // Se o valor atual não for uma das sugestões, preenche o campo
          // de personalizar com ele
          if (!_opcoesSugeridas.contains(_diasSelecionados)) {
            _personalizadoController.text = "$_diasSelecionados";
          }
        });
      }
    } catch (_) {
      setState(() {
        _mensagemErro = "Não foi possível carregar a configuração atual";
      });
    } finally {
      setState(() {
        _carregando = false;
      });
    }
  }

  Future<void> _salvar() async {
    // Se a pessoa digitou um valor personalizado, ele tem prioridade
    final digitado = int.tryParse(_personalizadoController.text);
    final diasParaSalvar = digitado ?? _diasSelecionados;

    if (diasParaSalvar == null || diasParaSalvar <= 0) {
      setState(() {
        _mensagemErro = "Escolha uma opção ou digite um número válido";
      });
      return;
    }

    setState(() {
      _salvando = true;
      _mensagemErro = null;
    });

    try {
      final token = await _pegarToken();
      final resposta = await http.put(
        Uri.parse("$_urlBase/configuracao"),
        headers: {
          "Content-Type": "application/json",
          "Authorization": "Bearer $token",
        },
        body: jsonEncode({"dias_alerta": diasParaSalvar}),
      );

      if (resposta.statusCode == 200) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Alerta atualizado com sucesso!")),
          );
          Navigator.of(context).pop();
        }
      } else {
        setState(() {
          _mensagemErro = "Não foi possível salvar";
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
    return Scaffold(
      backgroundColor: const Color(0xFFD2D0D0),
      body: SafeArea(
        // Com o teclado aberto a tela rola, em vez de estourar o espaço
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 32,
              ),
              child: IntrinsicHeight(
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
                      "Definir alerta\nde vencimento",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.fredoka(
                        fontSize: 26,
                        fontWeight: FontWeight.w600,
                        color: Colors.black,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 20),

              Text(
                "Informe com quantos dias de antecedência você deseja "
                "ser alertado sobre produtos próximos do vencimento.",
                style: GoogleFonts.fredoka(fontSize: 15, color: Colors.black87),
              ),
              const SizedBox(height: 24),

              if (_carregando)
                const Center(child: CircularProgressIndicator())
              else ...[
                Text(
                  "Alertar produtos vencendo em:",
                  style: GoogleFonts.fredoka(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 12),

                // As 3 opções sugeridas (7 / 15 / 30 dias)
                ..._opcoesSugeridas.map((dias) => _opcaoDias(dias)),

                const SizedBox(height: 8),

                // Opção "Personalizar"
                InkWell(
                  onTap: () {
                    setState(() {
                      _diasSelecionados = null;
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        Text(
                          "Personalizar",
                          style: GoogleFonts.fredoka(
                            fontSize: 18,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 70,
                          height: 38,
                          child: TextField(
                            controller: _personalizadoController,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            onChanged: (_) {
                              setState(() {
                                _diasSelecionados = null;
                              });
                            },
                            decoration: InputDecoration(
                              hintText: "dias",
                              filled: true,
                              fillColor: Colors.white,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(
                                  color: Colors.black45,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              if (_mensagemErro != null) ...[
                const SizedBox(height: 16),
                Text(
                  _mensagemErro!,
                  style: GoogleFonts.fredoka(color: Colors.red),
                  textAlign: TextAlign.center,
                ),
              ],

              const Spacer(),

              SizedBox(
                height: 45,
                child: ElevatedButton(
                  onPressed: _salvando ? null : _salvar,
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
                          "Salvar",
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
        ),
      ),
    );
  }

  Widget _opcaoDias(int dias) {
    final bool selecionado = _diasSelecionados == dias;
    return InkWell(
      onTap: () {
        setState(() {
          _diasSelecionados = dias;
          _personalizadoController.clear();
        });
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(
              selecionado ? Icons.check_circle : Icons.radio_button_unchecked,
              color: selecionado ? const Color(0xFF48A76B) : Colors.black45,
            ),
            const SizedBox(width: 12),
            Text(
              "$dias dias",
              style: GoogleFonts.fredoka(
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _personalizadoController.dispose();
    super.dispose();
  }
}
