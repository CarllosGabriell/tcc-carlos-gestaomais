import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;

// Redefinir a senha por e-mail, em duas etapas:
//  1) informa o CPF e o servidor envia um código para o e-mail cadastrado;
//  2) informa o código recebido e a nova senha.
class RecuperarSenhaPage extends StatefulWidget {
  const RecuperarSenhaPage({super.key});

  @override
  State<RecuperarSenhaPage> createState() => _RecuperarSenhaPageState();
}

class _RecuperarSenhaPageState extends State<RecuperarSenhaPage> {
  final String _urlBase = "http://127.0.0.1:5000";

  final TextEditingController _cpfController = TextEditingController();
  final TextEditingController _codigoController = TextEditingController();
  final TextEditingController _senhaController = TextEditingController();
  final TextEditingController _confirmaController = TextEditingController();

  bool _codigoEnviado = false; // false: etapa 1 / true: etapa 2
  bool _senhaVisivel = false;
  bool _carregando = false;
  String? _mensagemErro;
  String? _mensagemInfo;

  String get _cpfSomenteNumeros =>
      _cpfController.text.replaceAll(RegExp(r'[^0-9]'), '');

  // Texto de erro devolvido pelo servidor (ou um texto padrão)
  String _erroDaResposta(http.Response resposta, String padrao) {
    if (resposta.statusCode == 429) {
      return "Muitas tentativas. Aguarde alguns minutos e tente de novo.";
    }
    final texto = utf8.decode(resposta.bodyBytes).trim();
    if (texto.isEmpty || texto.length > 120 || texto.startsWith("<")) {
      return "$padrao (${resposta.statusCode})";
    }
    return texto;
  }

  Future<void> _enviarCodigo() async {
    if (_cpfSomenteNumeros.length != 11) {
      setState(() => _mensagemErro = "Informe o CPF completo");
      return;
    }

    setState(() {
      _carregando = true;
      _mensagemErro = null;
      _mensagemInfo = null;
    });

    try {
      final resposta = await http
          .post(
            Uri.parse("$_urlBase/solicitar_codigo_email"),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({"cpf": _cpfSomenteNumeros}),
          )
          .timeout(const Duration(seconds: 8));

      if (!mounted) return;

      if (resposta.statusCode == 200) {
        setState(() {
          _carregando = false;
          _codigoEnviado = true;
          _mensagemInfo =
              "Se o CPF tiver um e-mail cadastrado, enviamos um código "
              "de 6 dígitos. Ele vale por 15 minutos.";
        });
      } else {
        setState(() {
          _carregando = false;
          _mensagemErro =
              _erroDaResposta(resposta, "Não foi possível enviar o código");
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _carregando = false;
          _mensagemErro = "Não foi possível conectar ao servidor";
        });
      }
    }
  }

  Future<void> _redefinir() async {
    final codigo = _codigoController.text.trim();
    final senha = _senhaController.text;

    if (codigo.length != 6) {
      setState(() => _mensagemErro = "Informe o código de 6 dígitos");
      return;
    }
    if (!RegExp(r'^(?=.*[a-z])(?=.*[0-9])[a-z0-9]{8,}$').hasMatch(senha)) {
      setState(
        () => _mensagemErro =
            "A senha deve ter ao menos 8 caracteres, com letras minúsculas e números",
      );
      return;
    }
    if (senha != _confirmaController.text) {
      setState(() => _mensagemErro = "As senhas não são iguais");
      return;
    }

    setState(() {
      _carregando = true;
      _mensagemErro = null;
    });

    try {
      final resposta = await http
          .post(
            Uri.parse("$_urlBase/redefinir_senha_email"),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({
              "cpf": _cpfSomenteNumeros,
              "codigo": codigo,
              "nova_senha": senha,
            }),
          )
          .timeout(const Duration(seconds: 8));

      if (!mounted) return;

      if (resposta.statusCode == 200) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _carregando = false;
          _mensagemErro =
              _erroDaResposta(resposta, "Não foi possível redefinir");
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _carregando = false;
          _mensagemErro = "Não foi possível conectar ao servidor";
        });
      }
    }
  }

  InputDecoration _decoracao(String rotulo, {Widget? sufixo}) {
    return InputDecoration(
      labelText: rotulo,
      labelStyle: GoogleFonts.fredoka(
        color: const Color(0xD7000000),
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
      filled: true,
      fillColor: Colors.black.withOpacity(0.2),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      suffixIcon: sufixo,
    );
  }

  Widget _botao(String texto, VoidCallback? aoTocar) {
    return SizedBox(
      height: 45,
      child: ElevatedButton(
        onPressed: aoTocar,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF075524),
          foregroundColor: Colors.white,
          elevation: 6,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
        child: _carregando
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(
                texto,
                style: GoogleFonts.fredoka(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final estiloCampo = GoogleFonts.fredoka(
      color: const Color(0xD7000000),
      fontSize: 15,
    );

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF48A76B), Colors.white],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back, size: 28),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                Text(
                  "Redefinir senha",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.fredoka(
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    shadows: const [
                      Shadow(
                        color: Color(0xFF154426),
                        offset: Offset(0, 3),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _codigoEnviado
                      ? "Digite o código que enviamos para o seu e-mail e "
                          "escolha a nova senha."
                      : "Informe o seu CPF. Enviaremos um código para o "
                          "e-mail cadastrado na sua conta.",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.fredoka(fontSize: 15, color: Colors.black87),
                ),
                const SizedBox(height: 28),

                TextField(
                  controller: _cpfController,
                  enabled: !_codigoEnviado,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(11),
                    _MascaraCpf(),
                  ],
                  style: estiloCampo,
                  decoration: _decoracao("CPF"),
                ),

                if (!_codigoEnviado) ...[
                  if (_mensagemErro != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _mensagemErro!,
                      style: GoogleFonts.fredoka(color: Colors.red),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 28),
                  _botao("Enviar código", _carregando ? null : _enviarCodigo),
                ] else ...[
                  if (_mensagemInfo != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _mensagemInfo!,
                      style: GoogleFonts.fredoka(
                        fontSize: 13,
                        color: const Color(0xFF075524),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 18),
                  TextField(
                    controller: _codigoController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    style: estiloCampo,
                    decoration: _decoracao("Código de 6 dígitos"),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _senhaController,
                    obscureText: !_senhaVisivel,
                    style: estiloCampo,
                    decoration: _decoracao(
                      "Nova senha",
                      sufixo: IconButton(
                        icon: Icon(
                          _senhaVisivel
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          color: const Color(0xD7000000),
                        ),
                        onPressed: () =>
                            setState(() => _senhaVisivel = !_senhaVisivel),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 4),
                    child: Text(
                      "Mínimo de 8 caracteres, com letras minúsculas e números.",
                      style: GoogleFonts.fredoka(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _confirmaController,
                    obscureText: !_senhaVisivel,
                    style: estiloCampo,
                    decoration: _decoracao("Confirmar nova senha"),
                  ),
                  if (_mensagemErro != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _mensagemErro!,
                      style: GoogleFonts.fredoka(color: Colors.red),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 28),
                  _botao("Redefinir senha", _carregando ? null : _redefinir),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _carregando
                        ? null
                        : () => setState(() {
                              _codigoEnviado = false;
                              _mensagemErro = null;
                              _mensagemInfo = null;
                            }),
                    child: Text(
                      "Não recebi o código",
                      style: GoogleFonts.fredoka(
                        color: const Color(0xFF333333),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _cpfController.dispose();
    _codigoController.dispose();
    _senhaController.dispose();
    _confirmaController.dispose();
    super.dispose();
  }
}

// Insere pontos e traço automaticamente: 123.456.789-00
class _MascaraCpf extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitos = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final buffer = StringBuffer();

    for (int i = 0; i < digitos.length; i++) {
      buffer.write(digitos[i]);
      if (i == 2 || i == 5) {
        if (i != digitos.length - 1) buffer.write('.');
      } else if (i == 8) {
        if (i != digitos.length - 1) buffer.write('-');
      }
    }

    final textoFormatado = buffer.toString();
    return TextEditingValue(
      text: textoFormatado,
      selection: TextSelection.collapsed(offset: textoFormatado.length),
    );
  }
}