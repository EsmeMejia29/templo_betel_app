import 'dart:async';
import 'dart:js_interop';
import 'package:flutter/foundation.dart';

@JS('temploBetelInstalacion')
external _InstalacionPwaJs? get _instalacionPwaJs;

@JS()
@staticInterop
class _InstalacionPwaJs {}

extension _InstalacionPwaJsExtension on _InstalacionPwaJs {
    external bool puedeInstalar();
    external void registrarOyente(JSFunction callback);
    external JSPromise<JSString> solicitarInstalacion();
    external bool yaEstaInstalada();
}

class InstalacionPwaService {
  bool yaEstaInstalada() {
        if (!kIsWeb) {
            return true;
        }
        final puente = _instalacionPwaJs;
        if (puente == null) {
            return false;
        }
        return puente.yaEstaInstalada();
    }
    
    InstalacionPwaService._();

    static final InstalacionPwaService instancia = InstalacionPwaService._();

    final ValueNotifier<bool> disponibleParaInstalar = ValueNotifier<bool>(false);
    bool _inicializado = false;

    void inicializar() {
        if (!kIsWeb || _inicializado) {
            return;
        }
        _inicializado = true;

        final puente = _instalacionPwaJs;
        if (puente == null) {
            return;
        }

        disponibleParaInstalar.value = puente.puedeInstalar();

        puente.registrarOyente(
            ((JSBoolean disponible) {
                disponibleParaInstalar.value = disponible.toDart;
            }).toJS,
        );
    }

    Future<String> instalarApp() async {
        if (!kIsWeb) {
            return 'no_disponible';
        }
        final puente = _instalacionPwaJs;
        if (puente == null) {
            return 'no_disponible';
        }
        final respuesta = await puente.solicitarInstalacion().toDart;
        disponibleParaInstalar.value = puente.puedeInstalar();
        return respuesta.toDart;
    }
}