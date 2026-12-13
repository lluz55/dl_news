// NIP-07 (extensão do navegador) — só existe na Web; fora dela
// [connectNip07Signer] devolve `null`.
export 'nip07_signer_stub.dart'
    if (dart.library.js_interop) 'nip07_signer_web.dart';
