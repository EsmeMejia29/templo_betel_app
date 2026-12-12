import 'dart:convert';
import 'package:http/http.dart' as http;

typedef RegistroDatos = Map<String, dynamic>;

class ActividadMes {
    final DateTime date;
    final String activity;

    const ActividadMes({
        required this.date,
        required this.activity,
    });

    factory ActividadMes.fromJson(RegistroDatos json) {
        final textoFecha = json['date']?.toString() ?? '';
        final partes = textoFecha.split('-');
        final ahora = DateTime.now();

        final anio = partes.isNotEmpty ? (int.tryParse(partes[0]) ?? ahora.year) : ahora.year;
        final mes = partes.length > 1 ? (int.tryParse(partes[1]) ?? ahora.month) : ahora.month;
        final dia = partes.length > 2 ? (int.tryParse(partes[2]) ?? 1) : 1;

        return ActividadMes(
            date: DateTime(anio, mes, dia),
            activity: json['activity']?.toString() ?? '',
        );
    }
}

class DevotionalService {
    static const String _clave = 'ef57c7734951ac3182e6b5a49fe9077532b600b0af7b1bf5e80076ceaf06ccb4';
    static const String _endpointAuth = 'https://templobetel.vercel.app/api/devotional-auth';
    static const String _firebaseApiKey = 'AIzaSyAW2Ow7zktdFKFeCbpPOK6TFbZsFqG3Wfo';
    static const String _projectId = 'betel-notes';

    String? _idToken;
    DateTime? _tokenExpiry;

    Future<String> _obtenerTokenValido() async {
        if (_idToken != null && _tokenExpiry != null && DateTime.now().isBefore(_tokenExpiry!)) {
            return _idToken!;
        }

        final resVercel = await http.post(
            Uri.parse(_endpointAuth),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'action': 'reader', 'key': _clave}),
        );

        if (resVercel.statusCode != 200) {
            throw Exception('Error auth Vercel (${resVercel.statusCode}): ${resVercel.body}');
        }

        final dataVercel = jsonDecode(resVercel.body) as RegistroDatos;
        final String customToken = dataVercel['token'];

        final resFirebase = await http.post(
            Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=$_firebaseApiKey'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'token': customToken, 'returnSecureToken': true}),
        );

        if (resFirebase.statusCode != 200) {
            throw Exception('Error login Firebase (${resFirebase.statusCode}): ${resFirebase.body}');
        }

        final dataFirebase = jsonDecode(resFirebase.body) as RegistroDatos;
        _idToken = dataFirebase['idToken'];
        final int expiresIn = int.tryParse(dataFirebase['expiresIn']?.toString() ?? '3600') ?? 3600;
        _tokenExpiry = DateTime.now().add(Duration(seconds: expiresIn - 60));

        return _idToken!;
    }

    Future<List<ActividadMes>> leerActividadesMes(int anio, int mes) async {
        final String monthStr = '$anio-${mes.toString().padLeft(2, '0')}';

        final res = await http.post(
            Uri.parse(_endpointAuth),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
                'action': 'activities',
                'key': _clave,
                'month': monthStr,
            }),
        );

        if (res.statusCode == 404) {
            return [];
        }
        if (res.statusCode != 200) {
            throw Exception('Error al obtener actividades (${res.statusCode}): ${res.body}');
        }

        final RegistroDatos data = jsonDecode(res.body) as RegistroDatos;
        final List listaCruda = data['activities'] is List ? data['activities'] as List : [];
        final List<ActividadMes> actividades = [];

        for (final item in listaCruda) {
            if (item is Map) {
                final mapaItem = RegistroDatos.from(item);
                final actividad = ActividadMes.fromJson(mapaItem);
                if (actividad.activity.trim().isNotEmpty) {
                    actividades.add(actividad);
                }
            }
        }

        actividades.sort((a, b) => a.date.compareTo(b.date));
        return actividades;
    }

    Future<RegistroDatos?> leerIndice() async {
        return _obtenerDocumento('devotionalBible', '_index');
    }

    Future<RegistroDatos?> leerPlanMes(int anio, int mes) async {
        final String docId = '$anio-${mes.toString().padLeft(2, '0')}';
        return _obtenerDocumento('devotionalPlan', docId);
    }

    Future<RegistroDatos?> leerCapitulo(String libro, int capitulo) async {
        final String docId = _idCapitulo(libro, capitulo);
        return _obtenerDocumento('devotionalBible', docId);
    }

    Future<RegistroDatos?> _obtenerDocumento(String coleccion, String docId) async {
        final token = await _obtenerTokenValido();
        final url = Uri.parse(
            'https://firestore.googleapis.com/v1/projects/$_projectId/databases/(default)/documents/$coleccion/$docId',
        );

        final res = await http.get(
            url,
            headers: {'Authorization': 'Bearer $token'},
        );

        if (res.statusCode == 404) return null;
        if (res.statusCode != 200) {
            throw Exception('Error Firestore (${res.statusCode}): ${res.body}');
        }

        final RegistroDatos json = jsonDecode(res.body) as RegistroDatos;
        final campos = json['fields'] is Map ? RegistroDatos.from(json['fields'] as Map) : null;
        return _convertirCamposFirestore(campos);
    }

    RegistroDatos _convertirCamposFirestore(RegistroDatos? fields) {
        if (fields == null) return {};
        final RegistroDatos resultado = {};

        fields.forEach((clave, valor) {
            if (valor is Map) {
                if (valor.containsKey('stringValue')) {
                    resultado[clave] = valor['stringValue'];
                } else if (valor.containsKey('integerValue')) {
                    resultado[clave] = int.tryParse(valor['integerValue'].toString());
                } else if (valor.containsKey('doubleValue')) {
                    resultado[clave] = valor['doubleValue'];
                } else if (valor.containsKey('booleanValue')) {
                    resultado[clave] = valor['booleanValue'];
                } else if (valor.containsKey('mapValue')) {
                    final subCampos = valor['mapValue'] is Map && valor['mapValue']['fields'] is Map
                        ? RegistroDatos.from(valor['mapValue']['fields'] as Map)
                        : null;
                    resultado[clave] = _convertirCamposFirestore(subCampos);
                } else if (valor.containsKey('arrayValue')) {
                    final List valores = valor['arrayValue'] is Map && valor['arrayValue']['values'] is List
                        ? valor['arrayValue']['values'] as List
                        : [];
                    resultado[clave] = valores.map((v) {
                        if (v is Map && v.containsKey('stringValue')) return v['stringValue'];
                        return v;
                    }).toList();
                } else {
                    resultado[clave] = valor;
                }
            }
        });

        return resultado;
    }

    String _idCapitulo(String libro, int capitulo) {
        String slug = libro.toLowerCase().trim();
        const acentos = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u'};
        acentos.forEach((k, v) => slug = slug.replaceAll(k, v));
        slug = slug.replaceAll(RegExp(r'\s+'), '-');
        return '$slug-$capitulo';
    }
}