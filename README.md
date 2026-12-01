# CuidaTech — módulo de queda (projeto Flutter)

App do celular da família + app do relógio Wear OS que detecta quedas.
Leia `docs/MODULO_QUEDA.md`: como gerar os APKs, o que foi testado, rastreabilidade com a ficha técnica.

- Banco: `bash database/tests/run_tests.sh` (38 testes, precisa de PostgreSQL 15+)
- Gerar plataforma Android: `bash tool/bootstrap.sh`

## Versão só celular (flavor `solo`)

O próprio celular do idoso detecta a queda (acelerômetro + giroscópio), sem relógio. Reaproveita o serviço
Kotlin, o pareamento (código de 12 caracteres) e as Edge Functions do relógio: nada muda no servidor.

    flutter run --flavor solo -t lib/main_solo.dart --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...

- App separado (`br.com.cuidatech.solo`, "CuidaTech Queda"): pode ficar instalado junto com o app de quem cuida.
- Sem pulso e sem "relógio no corpo": o evento vai sem BPM. Pressão (barômetro) entra se o celular tiver.
- Pareia como dispositivo do idoso: parear o celular **revoga o relógio anterior** (RF42). Um idoso, um dispositivo.
- Usa serviço em primeiro plano + wake lock parcial: gasta mais bateria que no relógio.
- Limiares do detector são os mesmos do relógio e NÃO foram calibrados para celular no bolso/cintura.
