# Módulo de detecção de queda — CuidaTech

Módulo do relógio (Wear OS) que detecta queda, pergunta "Você está bem?" por 30 s e, sem resposta,
avisa a família. **Sem plano Premium: todos os sensores e recursos ficam ativos.**

## O que foi verificado e o que não foi

| Parte | Situação |
|---|---|
| `database/` (schema, 3 migrações, testes) | **Executado** num Postgres 16 real: `bash database/tests/run_tests.sh`. Usa o Anexo B inteiro. |
| `supabase/functions/*.ts` | Só a sintaxe foi checada (esbuild). Não rodou no Deno nem contra o Supabase. |
| `lib/`, `test/`, `tool/`, Gradle | **Não compilado.** Sem SDK Flutter no ambiente de desenvolvimento; o primeiro build (no GitHub Actions ou na sua máquina) é o primeiro teste real. |
| `android/.../watch/` (Kotlin) | **Não compilado, nunca rodou num relógio.** |
| Limiares de queda | **Não calibrados** com quedas reais. Teste com o relógio e ajuste em `FallDetector.kt`. |

## Rastreabilidade com a ficha técnica v0.3

| Item | Onde |
|---|---|
| RF24 fila offline ≤ 200 | `EventQueue.kt` (+ teste) |
| RF25 push genérico | `_shared/push.ts` ("Novo aviso no CuidaTech", sem dados pessoais) |
| RF41 código 12 caracteres, 10 min | `create_pairing_code` (testado) |
| RF42 novo relógio revoga o anterior | `redeem_pairing_code` (testado) |
| RF43 relógio nunca recebe a senha | token de dispositivo; só o hash fica no banco |
| RN07 código de uso único | `redeem_pairing_code` (testado) |
| RN08 horário do relógio ≠ do servidor | `occurred_at` / `received_at` (testado); cartão mostra os dois |
| RN09 "Estou bem" só cancela a contagem | `FallDetectionService.startCountdown` |
| RN10 "recebido" ≠ socorro | `FallEventCard`, `WatchHome` (texto) |
| RNF05 reenvio idempotente | UUID gerado no relógio + `ON CONFLICT DO NOTHING` (testado, CT18) |
| CT11 / CT12 / CT18 | `test/watch_module_test.dart`, testes SQL |
| CT15 isolamento entre famílias | testes SQL |
| CT19 relógio em 200 px | `test/watch_module_test.dart` |
| Telas S09–S13, S29–S32, S36 | `watch_connect_page.dart`, `watch_home.dart`, `fall_event_card.dart` |

## Mudanças propostas para a ficha técnica (v0.4)

1. **RF27 / planos:** detecção de queda sem restrição de plano (decisão do projeto: nada é Premium).
2. **RT01 (detecção desligada por padrão):** aqui ela liga ao tocar "Começar" no relógio. Decisão sua; a doc diz o contrário.
3. **Novos endpoints** `/functions/v1/watch-event` e `/functions/v1/watch-config` (áreas para o relógio) (o relógio envia o evento e baixa as áreas direto, com token de dispositivo). A seção 10.4 não os lista.
4. **Nova coluna** `care_events.details jsonb` (≤ 2 KB): pulso, pico do giroscópio, variação de pressão.
5. **SMS** do protótipo anterior foi removido: fora do escopo da doc.
6. **Paleta:** `cuida_tokens.dart` usa a da doc (9.1); o guia do Figma usa verde-escuro. Troque num só arquivo.

## Telas (inventário da doc 9.2)

| Tela | Onde | Backend usado |
|---|---|---|
| T01 Login / Cadastro / Esqueci a senha | `login_page.dart` | Supabase Auth |
| T02 Início | `family/dashboard_page.dart` | eventos, remédios e sinais |
| T03 Avisos (filtros, "Verifiquei") | `family/alerts_page.dart` | `care_events` |
| T04 Saúde (5 tipos, gráfico, apagar) | `health/health_page.dart` | `vitals` |
| T05 Remédios (tomei, estoque, editar) | `health/meds_page.dart` | `medications`, `medication_logs` |
| T06 Perfil: ficha, contatos, família, relógio | `profile/*`, `members_page.dart` | `elders`, `contacts`, RPCs de família |
| T08 Modo idoso (SOS com confirmação, ligar, tomei) | `elder/elder_home_page.dart` | `care_events` + função `notify-event` |
| Rotina diária (feito hoje, modo idoso) | `profile/routine_page.dart` | `routine_items`, `routine_logs` |
| Áreas combinadas (cerca virtual) | `profile/geofences_page.dart` + `GeofenceMonitor.kt` | `geofences`, `watch-config`, evento `foraArea` |
| Relatório para consulta (PDF) | `report/report_page.dart`, `report_builder.dart` | gerado no aparelho; auditoria em `audit_log` |
| T09 Relógio | `watch/watch_home.dart` | `pair-device`, `watch-event` |
| T10 Navegação | `family/family_shell.dart` | — |
| T07 Planos | **não existe** (sem Premium) | — |

**Como funcionam as áreas combinadas:** o relógio baixa as áreas ativas e consentidas (`watch-config`) a cada 30 min e confere a posição a cada 3 min.
Avisa (`foraArea`) só na passagem de dentro para fora, depois de 2 leituras seguidas fora, ignora leituras imprecisas e espera 30 min entre avisos da mesma área.
Atraso típico do aviso: até cerca de 6 min. Consome bateria (o GPS é consultado a cada 3 min).

**Relatório PDF:** montado no aparelho com os últimos 200 sinais e 100 avisos carregados; cada exportação grava uma linha de auditoria (LGPD).

## Mudanças adicionais propostas para a ficha (v0.4)

- `export-report` (10.4) passa a ser gerado no aparelho, sem função no servidor; fica só a auditoria (`log_report_export`).
- O relógio passa a enviar `foraArea`; a área só vale com `geofences.authorized_at` preenchido (consentimento da pessoa).
- Nova tabela `routine_logs`: `routine_items.done_today` não zera sozinho sem agendador.
- A política "criar eventos" do Anexo B deixava qualquer membro criar qualquer tipo de evento (inclusive queda); a migração `20261202_telas.sql` restringe o celular a SOS, perdido, estou bem e teste.

## Como gerar os APKs

O projeto é um app Flutter completo (celular da família + relógio). Os arquivos de plataforma do Android
(Gradle etc.) são gerados pelo próprio Flutter: `tool/bootstrap.sh` faz isso e aplica a configuração do CuidaTech.

**Sem instalar nada (recomendado):** envie a pasta para um repositório no GitHub. O fluxo `.github/workflows/build.yml`
roda sozinho: gera a plataforma, analisa, roda os testes Dart e Kotlin e produz os dois APKs em *Actions → Build → Artifacts → apks*.
(Opcional: secrets `SUPABASE_URL` e `SUPABASE_ANON_KEY` para os APKs já virem apontando para o seu servidor.)

**Na sua máquina (Flutter 3.29+):**
```
bash tool/bootstrap.sh && flutter pub get
flutter run --flavor phone                          # demonstração, sem servidor
flutter build apk --debug --flavor watch -t lib/main_watch.dart --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
adb install build/app/outputs/flutter-apk/app-watch-debug.apk   # relógio em modo depuração por Wi-Fi
```

## Servidor (Supabase), passo a passo

1. No projeto Supabase, abra **SQL Editor** e rode, nesta ordem: `database/schema.sql`, `database/migrations/20261130_modulo_queda.sql`, `database/migrations/20261201_cadastro.sql`.
   Em **Authentication → Providers → Email**, deixe ligado; desligue "Confirm email" se quiser entrar sem confirmar o e-mail durante os testes.
2. `supabase functions deploy pair-device watch-event notify-event watch-config --no-verify-jwt` e o secret `FCM_SERVICE_ACCOUNT` (JSON do Firebase; opcional).
   `--no-verify-jwt` porque o relógio não tem login; as duas funções validam a autorização por dentro
   (`pair-device` e `notify-event` repassam o JWT do usuário; a RLS decide o acesso).
3. Push no celular (opcional): `--dart-define=FIREBASE_PROJECT_ID=... FIREBASE_API_KEY=... FIREBASE_APP_ID=... FIREBASE_SENDER_ID=...`

## Assinatura de release (opcional)

Sem isso o fluxo gera APKs de depuração, que funcionam e instalam por `adb`. Para APKs de release assinados:
```
keytool -genkey -v -keystore cuidatech.jks -alias cuidatech -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 cuidatech.jks      # copie a saída
```
Cadastre os secrets `KEYSTORE_BASE64` (a saída acima), `KEYSTORE_PASSWORD`, `KEY_ALIAS` (cuidatech) e `KEY_PASSWORD`. **Guarde o arquivo `.jks` e as senhas**: sem eles não dá para atualizar o app depois.

## Correção da ficha técnica (Anexo B)

O gatilho `handle_new_user` do Anexo B grava `name = ''` quando o cadastro não traz nome, o que viola o `check` de 1 a 80 caracteres e impede o cadastro.
A migração `20261201_cadastro.sql` o substitui (usa o nome informado, o início do e-mail ou "Usuário"). Sugere-se corrigir o Anexo B na v0.4.
Também pela doc, `invites` e `family_members` não aceitam escrita do cliente; por isso criar família, convidar e aceitar convite são funções no servidor.

## Limites conhecidos

- Brute force do código: 12 símbolos de 31 e 10 min tornam adivinhar inviável, mas o freio por IP da função é por instância. Ative rate limit na plataforma.
- A última posição vem do cache do sistema; pode ser antiga ou ausente. O evento sai mesmo assim.
- Relógio sem rede própria depende do celular por perto; sem conexão a queda fica na fila ("aviso esperando conexão") e sai quando a rede volta.
- Detecção de queda não é dispositivo médico: avise isso ao usuário nos termos de uso.
