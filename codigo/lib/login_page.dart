import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'recuperar_senha_page.dart';
import 'home_page.dart';
import 'widgets_padrao.dart';

class LoginPage extends StatefulWidget {
  // Aviso opcional mostrado ao abrir (ex.: "Sessão expirada...")
  final String? aviso;

  const LoginPage({super.key, this.aviso});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _cpfController = TextEditingController();
  final TextEditingController _senhaController = TextEditingController();

  bool _carregando = false;
  bool _senhaVisivel = false;
  String? _mensagemErro;
  bool _mensagemOk = false; // true: a mensagem é de sucesso (verde)

  final String _urlBase = "http://127.0.0.1:5000";

  @override
  void initState() {
    super.initState();
    _mensagemErro = widget.aviso;
  }

  // Abre a redefinição de senha; se der certo, avisa e pede o login
  Future<void> _abrirEsqueceuSenha() async {
    final alterou = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (context) => const RecuperarSenhaPage()),
    );
    if (alterou == true && mounted) {
      setState(() {
        _mensagemOk = true;
        _mensagemErro = "Senha alterada com sucesso. Entre com a nova senha.";
      });
    }
  }

  Future<void> _fazerLogin() async {
    setState(() {
      _mensagemOk = false;
      _carregando = true;
      _mensagemErro = null;
    });

    try {
      // Envia só os números do CPF para o backend, sem pontos/traço
      final cpfSemFormatacao =
          _cpfController.text.replaceAll(RegExp(r'[^0-9]'), '');

      final resposta = await http.post(
        Uri.parse("$_urlBase/login"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "cpf": cpfSemFormatacao,
          "senha": _senhaController.text,
        }),
      ).timeout(const Duration(seconds: 8));

      if (resposta.statusCode == 200) {
        final dados = jsonDecode(utf8.decode(resposta.bodyBytes));
        final token = dados["token"];
        final nome = dados["nome"];

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString("token", token);
        // Guarda o nome para a saudação da tela inicial ("Olá, Fulano")
        if (nome is String && nome.isNotEmpty) {
          await prefs.setString("nome", nome);
        } else {
          await prefs.remove("nome");
        }

        if (mounted) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (context) => const HomePage()),
          );
        }
      } else {
        setState(() {
          _mensagemErro = "CPF ou senha inválidos";
        });
      }
    } catch (erro) {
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
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF48A76B),
              Colors.white,
            ],
          ),
        ),
        child: SafeArea(
          // Com o teclado aberto a tela rola, em vez de estourar o espaço
          // (era isso que mostrava a tarja amarela de overflow).
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 48,
                ),
                child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  "GESTÃO +",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.fredoka(
                    color: Colors.white,
                    fontSize: 56,
                    fontWeight: FontWeight.w700,
                    shadows: const [
                      Shadow(
                        color: Color(0xFF154426),
                        offset: Offset(0, 4),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 40),
                Text(
                  "Seja - Bem Vindo!!!",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.fredoka(
                    color: Colors.black,
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  "Controle seu estoque com facilidade",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.fredoka(
                    color: Colors.black,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 60),

                // Campo de CPF, com máscara automática (###.###.###-##)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _cpfController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(11),
                        _MascaraCpf(),
                      ],
                      style: GoogleFonts.fredoka(
                        color: const Color(0xD7000000),
                        fontSize: 15,
                      ),
                      decoration: InputDecoration(
                        labelText: "Usuário",
                        labelStyle: GoogleFonts.fredoka(
                          color: const Color(0xD7000000),
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                        filled: true,
                        fillColor: Colors.black.withOpacity(0.2),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const TextoAjuda("Digite apenas os números do CPF."),
                  ],
                ),
                const SizedBox(height: 28),

                // Campo de senha, com botão de "olho" para mostrar/esconder
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _senhaController,
                      obscureText: !_senhaVisivel,
                      style: GoogleFonts.fredoka(
                        color: const Color(0xD7000000),
                        fontSize: 15,
                      ),
                      decoration: InputDecoration(
                        labelText: "Senha",
                        labelStyle: GoogleFonts.fredoka(
                          color: const Color(0xD7000000),
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                        filled: true,
                        fillColor: Colors.black.withOpacity(0.2),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _senhaVisivel
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: const Color(0xD7000000),
                          ),
                          onPressed: () {
                            setState(() {
                              _senhaVisivel = !_senhaVisivel;
                            });
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const TextoAjuda(
                      "A senha deve conter apenas letras minúsculas e números.",
                    ),
                  ],
                ),

                if (_mensagemErro != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _mensagemErro!,
                    style: GoogleFonts.fredoka(
                      color: _mensagemOk
                          ? const Color(0xFF075524)
                          : Colors.red,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],

                const SizedBox(height: 48),

                SizedBox(
                  height: 45,
                  child: ElevatedButton(
                    onPressed: _carregando ? null : _fazerLogin,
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
                            "Entrar",
                            style: GoogleFonts.fredoka(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 25),

                TextButton(
                  onPressed: _abrirEsqueceuSenha,
                  child: Text(
                    "Esqueceu a senha",
                    style: GoogleFonts.fredoka(
                      color: const Color(0xFF333333),
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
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

  @override
  void dispose() {
    _cpfController.dispose();
    _senhaController.dispose();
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