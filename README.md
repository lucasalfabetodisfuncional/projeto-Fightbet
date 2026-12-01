# FightBet

Aplicativo Flutter acadêmico para simular palpites esportivos em lutas de MMA. Os dados da conta, da carteira e dos palpites ficam no SQLite local; eventos e informações esportivas podem ser atualizados pela API da ESPN.

> **Aviso:** FightBet é apenas uma simulação acadêmica. Usa créditos fictícios, sem valor monetário. Não oferece apostas com dinheiro real, depósitos, saques, compra, venda ou transferência de créditos.

## Autor

**Dyuhan Lucas de Oliveira Ferreira** — desenvolvedor e autor do projeto.

**Rafael de Souza Oliveira** -- designer do projeto

## Identidade visual

| Uso | Cor |
| --- | --- |
| Destaque principal | `#E32636` |
| Fundo escuro | `#101114` |
| Cards e superfícies escuras | `#292D35` |
| Texto principal | `#FFFFFF` |

O aplicativo também oferece os temas claro, escuro e padrão do sistema. A escolha fica salva localmente.

## Perfis e acesso

- **Usuário autenticado:** acessa eventos, palpites, carteira, histórico, ranking e perfil.
- **Administrador:** conta autorizada para cadastrar e editar eventos, lutadores, confrontos e mercados, além de registrar resultados. O cadastro comum não permite escolher esse papel; ações restritas passam pela validação `requireAdmin()`.

O login local verifica senhas armazenadas como hash com salt. A opção **Lembrar acesso** controla se a sessão é salva no SQLite para a próxima abertura. Essa autenticação acadêmica não substitui a segurança de um backend.

## Funcionalidades

- **Eventos e lutadores:** consulta a API da ESPN, cache local e cadastros manuais. Quando dados manuais e da API correspondem, divergências são identificadas e o dado manual prevalece na apresentação. Se a API estiver indisponível, o catálogo local continua disponível.
- **Créditos fictícios:** saldo inicial configurável (1.000 por padrão), limites de 10 a 500 por palpite e histórico auditável. O SQLite aplica as movimentações de forma transacional e idempotente, sem permitir saldo negativo.
- **Palpites:** mercados demonstrativos de vencedor, método, duração e round de finalização. O valor da cotação é guardado no momento da confirmação; mercados fechados ou lutas iniciadas não aceitam novos palpites.
- **Resultados:** o administrador registra o resultado. A liquidação é feita uma única vez: vencedores recebem o retorno, perdedores mantêm o débito e cancelamentos devolvem os créditos.
- **Ranking:** considera somente palpites finalizados — vencedores e perdedores. Cada acerto vale 3 pontos; palpites perdedores valem 0. Pendentes e cancelados não entram no cálculo.
- **Perfil:** reúne informações da conta, saldo e movimentações, histórico de palpites, estatísticas, preferência de tema e saída da sessão.

## Organização do código

```text
lib/
  core/          cores, limites e tema
  data/          banco SQLite e repositórios
  models/        entidades e estados do domínio
  services/      autenticação, API, palpites, créditos, resultados e ranking
  screens/       splash, login, abas e telas complementares
  widgets/       componentes reutilizados
  main.dart      composição dos serviços e inicialização
test/            testes de serviços, banco, telas e navegação
android/         configuração e recursos nativos do Android
```

O schema do SQLite é versionado em `lib/data/database/app_database.dart`; novas alterações devem ser adicionadas por migração, sem apagar os dados existentes.

## Requisitos

- Flutter SDK instalado, com Dart compatível com `sdk: ^3.14.0` em `pubspec.yaml`.
- Emulador Android configurado ou dispositivo conectado para executar no Android.
- Acesso à internet para atualizar os dados da ESPN. O restante dos dados do FightBet é armazenado localmente.

## Executar no VS Code

1. Abra a pasta do projeto no VS Code e instale a extensão Flutter, caso ainda não esteja instalada.
2. No terminal integrado, execute:

   ```powershell
   flutter pub get
   ```

3. Selecione um emulador ou dispositivo na barra inferior do VS Code e pressione **F5**. Também é possível iniciar pelo terminal:

   ```powershell
   flutter devices
   flutter run
   ```

## Verificações

```powershell
dart format lib test
flutter analyze
flutter test --reporter expanded
```

## Gerar APK Android

Para gerar o APK de depuração usado na apresentação acadêmica:

```powershell
flutter build apk --debug
```

O arquivo será criado em:

```text
build/app/outputs/flutter-apk/app-debug.apk
```

Para instalar em um dispositivo conectado com ADB:

```powershell
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```
