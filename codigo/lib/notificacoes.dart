import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

// Lembrete diário de vencimento (notificação do sistema, aparece com o app
// fechado). O texto usa os números da última vez que o app foi aberto.
class Notificacoes {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const int _idLembrete = 1;
  static const int _hora = 7; // lembrete às 7h
  static bool _pronto = false;
  static String _erroInicio = "";
  static String _erroLembrete = "";
  static String _etapa = "atualizarLembrete nunca foi chamado";

  // Chamar uma vez, antes de runApp
  static Future<void> iniciar() async {
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));

      const config = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _plugin.initialize(config);
      _pronto = true;
    } catch (e) {
      // Se algo falhar, o app segue funcionando, só sem notificações
      _pronto = false;
      _erroInicio = "$e";
    }
  }

  // Android 13+ exige a permissão do usuário para mostrar notificações
  static Future<void> pedirPermissao() async {
    if (!_pronto) await iniciar();
    if (!_pronto) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {}
  }

  // Reagenda o lembrete diário com os números mais recentes.
  // Sem nada vencido nem vencendo, cancela o lembrete.
  static Future<void> atualizarLembrete({
    required int vencidos,
    required int vencendo,
    required int diasAlerta,
  }) async {
    _etapa = "chamado (vencidos=$vencidos, vencendo=$vencendo)";
    if (!_pronto) await iniciar();
    if (!_pronto) {
      _etapa = "notificações não iniciaram";
      return;
    }

    try {
      await _plugin.cancel(_idLembrete);
      if (vencidos == 0 && vencendo == 0) {
        _etapa = "sem lotes vencidos/vencendo, lembrete cancelado";
        return;
      }

      final partes = <String>[];
      if (vencidos > 0) {
        partes.add(vencidos == 1 ? "1 lote vencido" : "$vencidos lotes vencidos");
      }
      if (vencendo > 0) {
        partes.add(
          vencendo == 1
              ? "1 lote vence em até $diasAlerta dias"
              : "$vencendo lotes vencem em até $diasAlerta dias",
        );
      }

      final agora = tz.TZDateTime.now(tz.local);
      var quando =
          tz.TZDateTime(tz.local, agora.year, agora.month, agora.day, _hora);
      if (!quando.isAfter(agora)) {
        quando = quando.add(const Duration(days: 1));
      }

      await _plugin.zonedSchedule(
        _idLembrete,
        "Gestão+: atenção ao vencimento",
        partes.join(" e "),
        quando,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'vencimento',
            'Vencimento de produtos',
            channelDescription: 'Lembrete diário de lotes vencidos ou vencendo',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        // Horário aproximado: dispensa a permissão de alarme exato
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        // Repete todos os dias na mesma hora
        matchDateTimeComponents: DateTimeComponents.time,
      );
      _etapa = "agendamento concluído";
      _erroLembrete = "";
    } catch (e) {
      _erroLembrete = "$e";
    }
  }

  // Diagnóstico: diz se o lembrete diário (id 1) está agendado no Android
  static Future<String> situacaoLembrete() async {
    if (!_pronto) await iniciar();
    if (!_pronto) return "notificações não iniciaram";
    try {
      final pendentes = await _plugin.pendingNotificationRequests();
      final agendado = pendentes.any((p) => p.id == _idLembrete);
      if (agendado) return "agendado";
      return _erroLembrete.isEmpty
          ? "NÃO agendado. Etapa: $_etapa"
          : "NÃO agendado: $_erroLembrete";
    } catch (e) {
      return "erro ao consultar: $e";
    }
  }

  // Diagnóstico: agenda uma notificação para daqui a 1 minuto, sem mexer no
  // lembrete diário. Devolve null se agendou, ou o motivo da falha.
  static Future<String?> agendarTeste() async {
    if (!_pronto) await iniciar();
    if (!_pronto) {
      return "As notificações não iniciaram: "
          "${_erroInicio.isEmpty ? "sem detalhe" : _erroInicio}";
    }
    try {
      final quando =
          tz.TZDateTime.now(tz.local).add(const Duration(minutes: 1));
      await _plugin.zonedSchedule(
        3,
        "Gestão+: teste de agendamento",
        "Se você leu isto, o agendamento funciona neste celular.",
        quando,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'vencimento',
            'Vencimento de produtos',
            channelDescription: 'Lembrete diário de lotes vencidos ou vencendo',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      final pendentes = await _plugin.pendingNotificationRequests();
      return pendentes.any((p) => p.id == 3)
          ? null
          : "O Android não guardou o agendamento";
    } catch (e) {
      return "Erro ao agendar: $e";
    }
  }

  // Mostra uma notificação na hora (usada para testar se as notificações
  // estão funcionando neste celular).
  // Devolve null se deu certo, ou o motivo da falha.
  static Future<String?> mostrarAgora() async {
    if (!_pronto) await iniciar();
    if (!_pronto) {
      return "As notificações não iniciaram: "
          "${_erroInicio.isEmpty ? "sem detalhe" : _erroInicio}";
    }
    try {
      final ativas = await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.areNotificationsEnabled();
      if (ativas == false) {
        return "Permissão negada. Ative em Configurações do Android > Apps > Notificações.";
      }

      await _plugin.show(
        2,
        "Gestão+: notificações ativadas",
        "Você receberá um lembrete diário sobre produtos vencidos ou vencendo.",
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'vencimento',
            'Vencimento de produtos',
            channelDescription: 'Lembrete diário de lotes vencidos ou vencendo',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
      return null;
    } catch (e) {
      return "Erro ao enviar: $e";
    }
  }

  // Ao sair da conta: não deixa lembrete agendado
  static Future<void> cancelar() async {
    if (!_pronto) return;
    try {
      await _plugin.cancel(_idLembrete);
    } catch (_) {}
  }
}