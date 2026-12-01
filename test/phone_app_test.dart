import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cuidatech/data/care_repository.dart';
import 'package:cuidatech/features/members_page.dart';
import 'package:cuidatech/main.dart';

Future<void> pumpApp(WidgetTester t, MockCareRepository repo) async {
  t.view.physicalSize = const Size(800, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(CuidaApp(repo: repo, live: false));
  await t.pumpAndSettle();
}

Future<void> tab(WidgetTester t, String label) async {
  await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
  await t.pumpAndSettle();
}

Future<void> end(WidgetTester t) => t.pumpWidget(const SizedBox()); // encerra os timers

void main() {
  testWidgets('T02: início mostra o que precisa de atenção; "Verifiquei" move para o histórico (T03)', (t) async {
    await pumpApp(t, MockCareRepository());
    expect(find.text('Precisa de atenção'), findsOneWidget);
    expect(find.textContaining('Possível queda'), findsOneWidget);
    await t.tap(find.text('Verifiquei').first);
    await t.pumpAndSettle();
    expect(find.textContaining('Possível queda'), findsNothing); // saiu da lista de atenção
    await tab(t, 'Avisos');
    expect(find.textContaining('Verificado por um membro'), findsOneWidget);
    await end(t);
  });

  testWidgets('T03: filtro de quedas', (t) async {
    await pumpApp(t, MockCareRepository());
    await tab(t, 'Avisos');
    expect(find.textContaining('Pediu ajuda'), findsOneWidget);
    await t.tap(find.text('Quedas'));
    await t.pumpAndSettle();
    expect(find.textContaining('Pediu ajuda'), findsNothing);
    expect(find.textContaining('Possível queda'), findsOneWidget);
    await end(t);
  });

  testWidgets('T05: marcar "tomei" atualiza o resumo do início', (t) async {
    await pumpApp(t, MockCareRepository());
    expect(find.textContaining('Remédios hoje: 0 de 2'), findsOneWidget);
    await tab(t, 'Remédios');
    expect(find.textContaining('Losartana'), findsOneWidget);
    expect(find.textContaining('hora de comprar'), findsOneWidget); // Metformina: 2 dias de estoque
    await t.tap(find.byKey(const Key('tomei-m1')));
    await t.pumpAndSettle();
    expect(find.textContaining('tomado hoje'), findsOneWidget);
    await tab(t, 'Início');
    expect(find.textContaining('Remédios hoje: 1 de 2'), findsOneWidget);
    await end(t);
  });

  testWidgets('T04: registrar pressão aparece como último valor', (t) async {
    await pumpApp(t, MockCareRepository());
    await tab(t, 'Saúde');
    expect(find.byKey(const Key('ultimo')), findsOneWidget);
    expect(find.text('128/82 mmHg'), findsWidgets);
    await t.tap(find.text('Registrar'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(0), '140');
    await t.enterText(find.byType(TextField).at(1), '90');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.byKey(const Key('ultimo'))).data, '140/90 mmHg');
    await end(t);
  });

  testWidgets('T04: valor inválido não salva', (t) async {
    await pumpApp(t, MockCareRepository());
    await tab(t, 'Saúde');
    await t.tap(find.text('Registrar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(find.text('Informe valores válidos.'), findsOneWidget);
    await end(t);
  });

  testWidgets('T06: contato com telefone inválido é recusado; válido entra na lista', (t) async {
    await pumpApp(t, MockCareRepository());
    await tab(t, 'Perfil');
    await t.tap(find.text('Contatos de emergência'));
    await t.pumpAndSettle();
    expect(find.textContaining('Marina'), findsOneWidget);
    await t.tap(find.text('Contato'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(0), 'Pedro');
    await t.enterText(find.byType(TextField).at(1), 'Neto');
    await t.enterText(find.byType(TextField).at(2), '123');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(find.textContaining('Telefone inválido'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(2), '(81) 98888-7777');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(find.textContaining('Pedro'), findsOneWidget);
    expect(find.textContaining('(81) 98888-7777'), findsOneWidget);
    await end(t);
  });

  testWidgets('T06: ficha carrega e salva', (t) async {
    await pumpApp(t, MockCareRepository());
    await tab(t, 'Perfil');
    await t.tap(find.text('Ficha de saúde'));
    await t.pumpAndSettle();
    expect(find.text('Lúcia'), findsOneWidget);
    expect(find.text('dipirona'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(2), 'dipirona, penicilina');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ficha de saúde'));
    await t.pumpAndSettle();
    expect(find.text('dipirona, penicilina'), findsOneWidget);
    await end(t);
  });

  testWidgets('T08: SOS pede confirmação e só então envia', (t) async {
    final repo = MockCareRepository();
    await pumpApp(t, repo);
    await tab(t, 'Perfil');
    await t.tap(find.text('Modo idoso'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sos')));
    await t.pumpAndSettle();
    expect(repo.sentEvents, isEmpty); // ainda não enviou
    await t.tap(find.text('Não'));
    await t.pumpAndSettle();
    expect(repo.sentEvents, isEmpty);
    await t.tap(find.byKey(const Key('sos')));
    await t.pumpAndSettle();
    await t.tap(find.text('Sim, chamar'));
    await t.pumpAndSettle();
    expect(repo.sentEvents, ['sos']);
    expect(find.textContaining('A família foi avisada'), findsOneWidget);
    await end(t);
  });

  testWidgets('T08: sem conexão, avisa a pessoa e sugere ligar', (t) async {
    final repo = MockCareRepository()..failSend = true;
    await pumpApp(t, repo);
    await tab(t, 'Perfil');
    await t.tap(find.text('Modo idoso'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('bem')));
    await t.pumpAndSettle();
    expect(find.textContaining('Não deu para enviar'), findsOneWidget);
    expect(find.textContaining('Marina (Filha)'), findsOneWidget); // botão de ligar
    await end(t);
  });

  testWidgets('T08: "Tomei" no modo idoso registra o remédio', (t) async {
    await pumpApp(t, MockCareRepository());
    await tab(t, 'Perfil');
    await t.tap(find.text('Modo idoso'));
    await t.pumpAndSettle();
    expect(find.textContaining('Losartana'), findsOneWidget);
    await t.tap(find.byKey(const Key('tomei-m1')));
    await t.pumpAndSettle();
    expect(find.textContaining('Losartana'), findsNothing);
    await end(t);
  });

  testWidgets('quem só visualiza não vê botões de edição', (t) async {
    await pumpApp(t, MockCareRepository(role: Role.visualizacao));
    expect(find.text('Verifiquei'), findsNothing);
    await tab(t, 'Saúde');
    expect(find.text('Registrar'), findsNothing);
    await tab(t, 'Remédios');
    expect(find.text('Remédio'), findsNothing);
    expect(t.widget<Checkbox>(find.byKey(const Key('tomei-m1'))).onChanged, isNull);
    await tab(t, 'Perfil');
    expect(find.text('Relógio'), findsNothing); // só o responsável pareia
    await end(t);
  });

  testWidgets('conta nova: cria a família e depois cadastra a pessoa', (t) async {
    await pumpApp(t, MockCareRepository(empty: true));
    expect(find.text('Criar família'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'Família Silva');
    await t.tap(find.text('Criar família'));
    await t.pumpAndSettle();
    await t.tap(find.text('Adicionar pessoa'));
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Salvar')).onPressed, isNull); // exige consentimento
    await t.enterText(find.byType(TextField).at(0), 'Maria');
    await t.enterText(find.byType(TextField).at(1), '79');
    await t.tap(find.byType(CheckboxListTile));
    await t.pump();
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(find.text('Maria'), findsWidgets); // já está no app, com a navegação
    expect(find.byType(NavigationBar), findsOneWidget);
    await end(t);
  });

  testWidgets('convite inválido mostra mensagem clara', (t) async {
    await pumpApp(t, MockCareRepository(empty: true));
    await t.enterText(find.byType(TextField).at(1), 'ZZZZ ZZZZ');
    await t.tap(find.text('Entrar na família'));
    await t.pumpAndSettle();
    expect(find.textContaining('Convite inválido ou expirado'), findsOneWidget);
    await end(t);
  });

  testWidgets('responsável gera convite de 7 dias; cuidador não vê os botões', (t) async {
    final repo = MockCareRepository();
    await t.pumpWidget(MaterialApp(home: MembersPage(repo: repo, family: FamilyInfo('f1', 'Oliveira', Role.responsavel), myUserId: 'u1')));
    await t.pumpAndSettle();
    await t.tap(find.text('Como cuidador'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('invite')), findsOneWidget);
    expect(find.textContaining('7 dias'), findsOneWidget);
    await t.pumpWidget(MaterialApp(home: MembersPage(repo: repo, family: FamilyInfo('f1', 'Oliveira', Role.cuidador), myUserId: 'u2')));
    await t.pumpAndSettle();
    expect(find.text('Como cuidador'), findsNothing);
  });
}
