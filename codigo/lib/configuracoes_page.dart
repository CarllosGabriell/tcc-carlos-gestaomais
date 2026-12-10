import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'login_page.dart';
import 'notificacoes.dart';
import 'alerta_vencimento_page.dart';
import 'sessao.dart';

class ConfiguracoesPage extends StatelessWidget {
  const ConfiguracoesPage({super.key});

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
                      "Configurações",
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
              const SizedBox(height: 20),

              _itemConfig(
                context: context,
                icone: null,
                titulo: "Definir alerta vencimento",
                subtitulo:
                    "Configure quantos dias antes\ndo vencimento deseja ser alertado",
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const AlertaVencimentoPage(),
                    ),
                  );
                },
              ),
              const Divider(color: Colors.black26, height: 1),

              _itemConfig(
                context: context,
                icone: Icons.notifications_outlined,
                titulo: "Notificações",
                subtitulo: "Ative e teste o lembrete de vencimento",
                onTap: () => _testarNotificacao(context),
              ),
              const Divider(color: Colors.black26, height: 1),

              _itemConfig(
                context: context,
                icone: Icons.format_paint_outlined,
                titulo: "Tema",
                subtitulo: "Escolha o tema do app",
                onTap: () => _emBreve(context),
              ),
              const Divider(color: Colors.black26, height: 1),

              _itemConfig(
                context: context,
                icone: Icons.account_circle_outlined,
                titulo: "Conta",
                subtitulo: "Gerencie sua conta",
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const ContaPage(),
                    ),
                  );
                },
              ),
              const Divider(color: Colors.black26, height: 1),
            ],
          ),
        ),
      ),
    );
  }

  // Pede a permissão (se ainda não foi dada) e envia uma notificação de teste
  Future<void> _testarNotificacao(BuildContext context) async {
    await Notificacoes.pedirPermissao();
    final erro = await Notificacoes.mostrarAgora();
    final erroAgenda = await Notificacoes.agendarTeste();
    final lembrete = await Notificacoes.situacaoLembrete();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 10),
        content: Text(
          "Imediata: ${erro ?? "enviada"}\n"
          "Agendada (1 min): ${erroAgenda ?? "agendada, aguarde"}\n"
          "Lembrete diário: $lembrete",
        ),
      ),
    );
  }

  void _emBreve(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Em breve!")),
    );
  }

  Widget _itemConfig({
    required BuildContext context,
    required IconData? icone,
    required String titulo,
    required String subtitulo,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: [
            if (icone != null) ...[
              Icon(icone, size: 30, color: Colors.black),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: GoogleFonts.fredoka(
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitulo,
                    style: GoogleFonts.fredoka(
                      fontSize: 15,
                      color: const Color(0xFF7D7C7C),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.black, size: 28),
          ],
        ),
      ),
    );
  }
}

// Tela simples de "Conta", com a opção real de sair (logout)
class ContaPage extends StatelessWidget {
  const ContaPage({super.key});

  // Cadastra (ou troca) o e-mail da conta. É para ele que vai o código de
  // "Esqueceu a senha". Pede a senha atual para confirmar que é o dono.
  Future<void> _cadastrarEmail(BuildContext context) async {
    final emailController = TextEditingController();
    final senhaController = TextEditingController();

    final confirmou = await showDialog<bool>(
      context: context,
      builder: (contextDialogo) => AlertDialog(
        title: const Text("E-mail da conta"),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                "Usaremos este e-mail só para enviar o código quando você "
                "esquecer a senha.",
              ),
              const SizedBox(height: 12),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(labelText: "E-mail"),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: senhaController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: "Confirme sua senha atual",
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(contextDialogo).pop(false),
            child: const Text("Cancelar"),
          ),
          TextButton(
            onPressed: () => Navigator.of(contextDialogo).pop(true),
            child: const Text("Salvar"),
          ),
        ],
      ),
    );
    if (confirmou != true || !context.mounted) return;

    final email = emailController.text.trim();
    final senha = senhaController.text;
    if (email.isEmpty || senha.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Preencha o e-mail e a senha")),
      );
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString("token");

      final resposta = await http
          .post(
            Uri.parse("http://127.0.0.1:5000/cadastrar_email"),
            headers: {
              "Content-Type": "application/json",
              "Authorization": "Bearer $token",
            },
            body: jsonEncode({"email": email, "senha": senha}),
          )
          .timeout(const Duration(seconds: 8));

      if (!context.mounted) return;
      if (await sessaoExpirou(context, resposta.statusCode)) return;
      if (!context.mounted) return;

      String mensagem;
      if (resposta.statusCode == 200) {
        mensagem = "E-mail cadastrado com sucesso";
      } else if (resposta.statusCode == 401) {
        mensagem = "Senha incorreta";
      } else if (resposta.statusCode == 400) {
        mensagem = "E-mail inválido";
      } else if (resposta.statusCode == 429) {
        mensagem = "Muitas tentativas. Aguarde um minuto.";
      } else {
        mensagem = "Não foi possível salvar o e-mail (${resposta.statusCode})";
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mensagem)),
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Não foi possível conectar ao servidor")),
        );
      }
    }
  }

  Future<void> _sair(BuildContext context) async {
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Sair"),
        content: const Text("Tem certeza que deseja sair da sua conta?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text("Cancelar"),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text("Sair", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmou != true) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove("token");
    await prefs.remove("nome");
    await Notificacoes.cancelar();

    if (context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const LoginPage()),
        (rota) => false,
      );
    }
  }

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
                      "Conta",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.fredoka(
                        fontSize: 30,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 60),

              SizedBox(
                height: 45,
                child: ElevatedButton(
                  onPressed: () => _cadastrarEmail(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF48A76B),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                      side: const BorderSide(color: Colors.black),
                    ),
                  ),
                  child: Text(
                    "Cadastrar e-mail",
                    style: GoogleFonts.fredoka(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),


              SizedBox(
                height: 45,
                child: ElevatedButton(
                  onPressed: () => _sair(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFC62828),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  child: Text(
                    "Sair da conta",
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
    );
  }
}