import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:nfc_manager/nfc_manager.dart';

class CadastroAnimalScreen extends StatefulWidget {
  const CadastroAnimalScreen({super.key});

  @override
  State<CadastroAnimalScreen> createState() => _CadastroAnimalScreenState();
}

class _CadastroAnimalScreenState extends State<CadastroAnimalScreen> {
  final _formKey = GlobalKey<FormState>();

  // Campos do formulário
  String _tipoAnimal = 'Bovino';
  final List<String> _tiposAnimais = ['Bovino', 'Equino', 'Suíno', 'Ovino', 'Caprino'];

  final TextEditingController _pesoController = TextEditingController();
  DateTime _dataCadastro = DateTime.now();
  
  bool _agendarVacina = false;
  DateTime _dataVacina = DateTime.now().add(const Duration(days: 30));
  final TextEditingController _nomeVacinaController = TextEditingController();

  bool _doente = false;
  final TextEditingController _doencaController = TextEditingController();
  final TextEditingController _observacoesController = TextEditingController();

  @override
  void dispose() {
    _pesoController.dispose();
    _doencaController.dispose();
    _observacoesController.dispose();
    _nomeVacinaController.dispose();
    super.dispose();
  }

  // Seletor de Data
  Future<void> _selecionarData(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _dataCadastro,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && picked != _dataCadastro) {
      setState(() {
        _dataCadastro = picked;
      });
    }
  }

  // Seletor de Data da Vacina
  Future<void> _selecionarDataVacina(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _dataVacina,
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (picked != null && picked != _dataVacina) {
      setState(() {
        _dataVacina = picked;
      });
    }
  }

  // Ação principal: Valida formulário e inicia o fluxo NFC (Read Before Write)
  void _iniciarFluxoNfc() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    // Exibir Dialog de Carregamento / Instrução NFC
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: const Padding(
            padding: EdgeInsets.symmetric(vertical: 20.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: Color(0xFF00853B)),
                SizedBox(height: 24),
                Text(
                  'Aproxime a tag NFC...',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 8),
                Text(
                  'Mantenha o celular próximo à tag para realizar a leitura ou gravação.',
                  style: TextStyle(fontSize: 14, color: Colors.grey),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      },
    );

    try {
      // Verificar se NFC está disponível no dispositivo
      bool isAvailable = await NfcManager.instance.isAvailable();
      if (!isAvailable) {
        if (mounted) Navigator.pop(context); // Fechar dialog
        _mostrarErro('NFC não está disponível neste dispositivo.');
        return;
      }

      // Iniciar Sessão NFC
      NfcManager.instance.startSession(
        onDiscovered: (NfcTag tag) async {
          try {
            Ndef? ndef = Ndef.from(tag);

            // PASSO A - Leitura Prévia dos registros NDEF
            bool tagPossuiDados = false;
            Map<String, dynamic> dadosLidos = {};

            if (ndef != null && ndef.cachedMessage != null && ndef.cachedMessage!.records.isNotEmpty) {
              for (var record in ndef.cachedMessage!.records) {
                // Verificar payload NDEF (geralmente UTF-8 com prefixo de idioma)
                try {
                  String payloadStr = utf8.decode(record.payload);
                  // Remover prefixo de linguagem se presente (ex: en, pt)
                  if (payloadStr.length > 3 && payloadStr.startsWith(RegExp(r'[a-z]{2}'))) {
                    payloadStr = payloadStr.substring(3);
                  }
                  Map<String, dynamic> parsedJson = jsonDecode(payloadStr);
                  if (parsedJson.containsKey('tipo') || parsedJson.containsKey('peso')) {
                    dadosLidos = parsedJson;
                    tagPossuiDados = true;
                    break;
                  }
                } catch (_) {
                  // Se não for JSON válido do app, ignora este registro
                }
              }
            }

            if (mounted) Navigator.pop(context); // Fechar Dialog de espera

            if (tagPossuiDados) {
              // PASSO B - Tag com Dados (Já cadastrada)
              NfcManager.instance.stopSession();
              _preencherDadosDaTag(dadosLidos);
            } else {
              // PASSO C - Tag Virgem (Vazia ou sem dados do app)
              await _gravarTagEEscritoNoBanco(ndef);
            }
          } catch (e) {
            if (mounted) Navigator.pop(context);
            NfcManager.instance.stopSession();
            _mostrarErro('Erro no processamento da tag NFC: $e');
          }
        },
      );
    } catch (e) {
      if (mounted) Navigator.pop(context);
      _mostrarErro('Erro ao iniciar sessão NFC: $e');
    }
  }

  // PASSO B: Popula o formulário com os dados lidos da tag
  void _preencherDadosDaTag(Map<String, dynamic> dados) {
    setState(() {
      _tipoAnimal = dados['tipo'] ?? 'Bovino';
      _pesoController.text = (dados['peso'] ?? '').toString();
      if (dados['dataCadastro'] != null) {
        _dataCadastro = DateTime.tryParse(dados['dataCadastro']) ?? DateTime.now();
      }
      _agendarVacina = dados['agendarVacina'] ?? false;
      if (dados['dataVacina'] != null) {
        _dataVacina = DateTime.tryParse(dados['dataVacina']) ?? DateTime.now();
      }
      _nomeVacinaController.text = dados['nomeVacina'] ?? '';
      
      _doente = dados['doente'] ?? false;
      _doencaController.text = dados['doenca'] ?? '';
      _observacoesController.text = dados['observacoes'] ?? '';
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Tag já cadastrada! Dados carregados para edição.'),
        backgroundColor: Colors.orange,
      ),
    );
  }

  // PASSO C: Gravação NDEF e Trava de Segurança com Banco de Dados
  Future<void> _gravarTagEEscritoNoBanco(Ndef? ndef) async {
    if (ndef == null || !ndef.isWritable) {
      NfcManager.instance.stopSession();
      _mostrarErro('Tag NFC protegida contra gravação ou incompatível.');
      return;
    }

    // Montar JSON com os dados do formulário atual
    final Map<String, dynamic> dadosFormulario = {
      'tipo': _tipoAnimal,
      'peso': double.tryParse(_pesoController.text) ?? 0.0,
      'dataCadastro': _dataCadastro.toIso8601String(),
      'agendarVacina': _agendarVacina,
      'dataVacina': _agendarVacina ? _dataVacina.toIso8601String() : null,
      'nomeVacina': _agendarVacina ? _nomeVacinaController.text : '',
      'doente': _doente,
      'doenca': _doente ? _doencaController.text : '',
      'observacoes': _observacoesController.text,
    };

    final String jsonString = jsonEncode(dadosFormulario);
    // Criar registro NDEF Text record
    final NdefMessage message = NdefMessage([
      NdefRecord.createText(jsonString),
    ]);

    try {
      // 1. Gravação Física na Tag NFC
      await ndef.write(message);
      NfcManager.instance.stopSession();

      // 2. Trava de Segurança: Apenas após sucesso absoluto na tag, simulamos o DB
      try {
        // TODO: Salvar no DB ou Firebase
        if (kDebugMode) {
          print('Sucesso físico NFC.');
        }
      } catch (dbError) {
        if (kDebugMode) {
          print('Erro pós-NFC: $dbError');
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cadastrado com sucesso!'),
            backgroundColor: Color(0xFF00853B),
          ),
        );
        Navigator.pop(context); // Voltar à tela inicial
      }
    } catch (e) {
      NfcManager.instance.stopSession();
      _mostrarErro('Falha ao gravar na tag NFC: $e');
    }
  }

  void _mostrarErro(String mensagem) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensagem), backgroundColor: Colors.red),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cadastro de Animal', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: Theme.of(context).colorScheme.primary,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Tipo de Animal (DropdownButton)
              DropdownButtonFormField<String>(
                value: _tipoAnimal,
                decoration: InputDecoration(
                  labelText: 'Tipo de Animal',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                items: _tiposAnimais.map((String tipo) {
                  return DropdownMenuItem<String>(
                    value: tipo,
                    child: Text(tipo),
                  );
                }).toList(),
                onChanged: (String? novoValor) {
                  if (novoValor != null) {
                    setState(() {
                      _tipoAnimal = novoValor;
                    });
                  }
                },
              ),
              const SizedBox(height: 16),

              // 2. Peso do Animal (TextField numérico)
              TextFormField(
                controller: _pesoController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Peso (kg)',
                  hintText: 'Ex: 450.5',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Por favor, informe o peso do animal.';
                  }
                  if (double.tryParse(value) == null) {
                    return 'Informe um número válido.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // 3. Data de Cadastro (DatePicker)
              InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Data de Cadastro',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${_dataCadastro.day.toString().padLeft(2, '0')}/${_dataCadastro.month.toString().padLeft(2, '0')}/${_dataCadastro.year}',
                      style: const TextStyle(fontSize: 16),
                    ),
                    TextButton.icon(
                      onPressed: () => _selecionarData(context),
                      icon: const Icon(Icons.calendar_today),
                      label: const Text('Alterar'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 4. Agendar Vacina (Switch)
              SwitchListTile(
                title: const Text('Agendar Vacina'),
                subtitle: const Text('Marcar para lembrete de vacinação'),
                value: _agendarVacina,
                activeColor: Theme.of(context).colorScheme.primary,
                onChanged: (bool value) {
                  setState(() {
                    _agendarVacina = value;
                    if (!value) _nomeVacinaController.clear();
                  });
                },
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              
              // Campos Condicionais da Vacina
              if (_agendarVacina) ...[
                const SizedBox(height: 16),
                InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Data da Vacinação',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_dataVacina.day.toString().padLeft(2, '0')}/${_dataVacina.month.toString().padLeft(2, '0')}/${_dataVacina.year}',
                        style: const TextStyle(fontSize: 16),
                      ),
                      TextButton.icon(
                        onPressed: () => _selecionarDataVacina(context),
                        icon: const Icon(Icons.event_note),
                        label: const Text('Alterar'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _nomeVacinaController,
                  decoration: InputDecoration(
                    labelText: 'Nome da Vacina',
                    hintText: 'Ex: Aftosa, Raiva...',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  validator: (value) {
                    if (_agendarVacina && (value == null || value.trim().isEmpty)) {
                      return 'Informe o nome da vacina.';
                    }
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 8),

              // 5. Status de Saúde (Doente?) (Switch)
              SwitchListTile(
                title: const Text('Status de Saúde'),
                subtitle: const Text('O animal apresenta sintomas ou está doente?'),
                value: _doente,
                activeColor: Colors.red,
                onChanged: (bool value) {
                  setState(() {
                    _doente = value;
                    if (!value) _doencaController.clear();
                  });
                },
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),

              // 6. Nome da Doença / Sintoma (Condicional)
              if (_doente) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _doencaController,
                  decoration: InputDecoration(
                    labelText: 'Nome da Doença / Sintoma',
                    hintText: 'Descreva os sintomas ou diagnóstico',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  validator: (value) {
                    if (_doente && (value == null || value.trim().isEmpty)) {
                      return 'Informe o nome da doença ou sintoma.';
                    }
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 16),

              // 7. Observações (TextField maxLines: 3)
              TextFormField(
                controller: _observacoesController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Observações',
                  hintText: 'Informações adicionais sobre o animal...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 32),

              // 8. Botão de Ação: Cadastrar / Ler Tag
              ElevatedButton.icon(
                onPressed: _iniciarFluxoNfc,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.nfc, size: 28),
                label: const Text(
                  'Cadastrar / Ler Tag',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
