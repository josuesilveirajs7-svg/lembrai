// Dados públicos do projeto Firebase; a proteção está em firestore.rules.
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

const _android = FirebaseOptions(
  apiKey: '',
  appId: '',
  messagingSenderId: '',
  projectId: '',
);
const _ios = FirebaseOptions(
  apiKey: '',
  appId: '',
  messagingSenderId: '',
  projectId: '',
);

const _web = FirebaseOptions(
  apiKey: 'AIzaSyCmWaZQ_qk5W2XtcwgyHShy8Xk5CRHQ1IQ',
  appId: '1:686609638131:web:5ee94e19d30833e79a0d86',
  messagingSenderId: '686609638131',
  projectId: 'lembrai-1ad8f',
  authDomain: 'lembrai-1ad8f.firebaseapp.com',
);

/// Cliente OAuth do tipo "Web", exigido pelo login do Google no Android.
const googleServerClientId = '';
const googleIosClientId = '';

FirebaseOptions? get opcoesFirebase {
  if (kIsWeb) return _web.apiKey.isEmpty ? null : _web;
  final o = switch (defaultTargetPlatform) {
    TargetPlatform.android => _android,
    TargetPlatform.iOS => _ios,
    _ => null,
  };
  return o == null || o.apiKey.isEmpty ? null : o;
}
