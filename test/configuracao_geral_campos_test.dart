import 'package:flutter_test/flutter_test.dart';
import 'package:producao_calcados/models/configuracao_geral.dart';
import 'package:producao_calcados/utils/configuracao_geral_campos.dart';

void main() {
  test('ficha padrão tem modelo, resfriamento, bico e três zonas', () {
    expect(
      parametrosPadraoConfiguracaoGeral.map((parametro) => parametro.nome),
      ['Resfriamento', 'Temperatura Bico', 'Zona 1', 'Zona 2', 'Zona 3'],
    );
  });

  test('reconhece nomes salvos com variações de acento e caixa', () {
    expect(casarParametroPadrao('resfriamento'), 'Resfriamento');
    expect(casarParametroPadrao('Temperatura do Bico'), 'Temperatura Bico');
    expect(casarParametroPadrao('TEMPERATURA BICO'), 'Temperatura Bico');
    expect(casarParametroPadrao('zona 2'), 'Zona 2');
    expect(casarParametroPadrao('ZONA10'), 'Zona 10');
    expect(casarParametroPadrao('Observação'), isNull);
    expect(numeroZonaConfiguracaoGeral('Zona 7'), 7);
    expect(numeroZonaConfiguracaoGeral('Pressão'), isNull);
  });

  test('identifica o campo do modelo', () {
    expect(ehCampoModeloConfiguracaoGeral('Modelo'), isTrue);
    expect(ehCampoModeloConfiguracaoGeral(' modelo '), isTrue);
    expect(ehCampoModeloConfiguracaoGeral('Modelo do sapato'), isTrue);
    expect(ehCampoModeloConfiguracaoGeral('Zona 1'), isFalse);

    expect(
      identificacaoConfiguracaoGeral(const [
        CampoConfiguracaoGeral(nome: 'Resfriamento', texto: '8'),
        CampoConfiguracaoGeral(nome: 'Modelo', texto: '6607'),
      ]),
      '6607',
    );
    expect(
      identificacaoConfiguracaoGeral(const [
        CampoConfiguracaoGeral(nome: 'Resfriamento', texto: '8'),
      ]),
      isNull,
    );
  });

  test('adiciona e remove o sufixo de graus', () {
    expect(formatarValorParametro('55', '°'), '55°');
    expect(formatarValorParametro('55°', '°'), '55°');
    expect(formatarValorParametro('8', null), '8');
    expect(limparValorComSufixo('55°', '°'), '55');
    expect(limparValorComSufixo('55 °C', '°'), '55');
    expect(limparValorComSufixo('8', null), '8');
    expect(sufixoParametroPorNome('Zona 9'), '°');
    expect(sufixoParametroPorNome('Pressão'), isNull);
  });

  test('ordena modelo, parâmetros padrão, zonas e extras', () {
    final campos = ordenarCamposConfiguracaoGeral(const [
      CampoConfiguracaoGeral(nome: 'Zona 10', texto: '180°'),
      CampoConfiguracaoGeral(nome: 'Zona 2', texto: '170°'),
      CampoConfiguracaoGeral(nome: 'Observação', texto: 'Conferir'),
      CampoConfiguracaoGeral(nome: 'Modelo', texto: '6607'),
      CampoConfiguracaoGeral(nome: 'Resfriamento', texto: '8'),
      CampoConfiguracaoGeral(nome: 'Zona 4', texto: '174°'),
      CampoConfiguracaoGeral(nome: 'Temperatura Bico', texto: '55°'),
      CampoConfiguracaoGeral(nome: 'Zona 1', texto: '168°'),
      CampoConfiguracaoGeral(nome: 'Zona 3', texto: '170°'),
    ]);

    expect(campos.map((campo) => campo.nome), [
      'Modelo',
      'Resfriamento',
      'Temperatura Bico',
      'Zona 1',
      'Zona 2',
      'Zona 3',
      'Zona 4',
      'Zona 10',
      'Observação',
    ]);
  });

  test('gera o texto da ficha no formato combinado', () {
    final texto = textoConfiguracaoGeral(const [
      CampoConfiguracaoGeral(nome: 'Zona 3', texto: '170°'),
      CampoConfiguracaoGeral(nome: 'Modelo', texto: '6607'),
      CampoConfiguracaoGeral(nome: 'Resfriamento', texto: '8'),
      CampoConfiguracaoGeral(nome: 'Zona 1', texto: '168°'),
      CampoConfiguracaoGeral(nome: 'Temperatura Bico', texto: '55°'),
      CampoConfiguracaoGeral(nome: 'Zona 2', texto: '170°'),
    ]);

    expect(texto, '''
Modelo: 6607
Resfriamento: 8
Temperatura Bico: 55°
Zona 1: 168°
Zona 2: 170°
Zona 3: 170°''');
  });

  test('exibe a unidade mesmo em valores antigos sem graus', () {
    final texto = textoExibicaoConfiguracaoGeral(const [
      CampoConfiguracaoGeral(nome: 'Modelo', texto: '4929'),
      CampoConfiguracaoGeral(nome: 'Temperatura Bico', texto: '55'),
      CampoConfiguracaoGeral(nome: 'zona 1', texto: '168'),
      CampoConfiguracaoGeral(nome: 'Pressão', texto: '99'),
    ]);

    expect(texto, '''
Modelo: 4929
Temperatura Bico: 55°
zona 1: 168°
Pressão: 99''');
  });
}
