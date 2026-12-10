import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'login_page.dart';

// Chamada logo depois de cada requisição ao servidor.
// Se o servidor disser que o token venceu ou é inválido (401 ou 422), apaga
// os dados da sessão e leva o usuário para o login.
// Devolve true quando a sessão expirou (quem chamou deve parar por aí).
Future<bool> sessaoExpirou(BuildContext context, int statusCode) async {
  if (statusCode != 401 && statusCode != 422) return false;

  final prefs = await SharedPreferences.getInstance();
  await prefs.remove("token");
  await prefs.remove("nome");

  if (context.mounted) {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (context) => const LoginPage(
          aviso: "Sessão expirada. Entre novamente.",
        ),
      ),
      (rota) => false,
    );
  }
  return true;
}