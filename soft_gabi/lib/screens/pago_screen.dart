import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/catalogo.dart';
import '../providers/cantina_scope.dart';
import '../theme.dart';
import '../utils/formato.dart';
import '../utils/pedidos_util.dart';
import 'auth_screen.dart';
import 'creditos_screen.dart';

/// Lo que devuelve PagoScreen al confirmar.
class ResultadoPago {
  final String metodo; // 'transferencia' | 'mercadopago' | 'tarjeta' | 'efectivo'
  final String? horaRetiro; // "HH:MM" o null = lo antes posible
  final int? pagaCon; // solo efectivo

  const ResultadoPago({required this.metodo, this.horaRetiro, this.pagaCon});
}

class _MetodoPago {
  final String id;
  final String icono;
  final String titulo;
  final Color color;

  const _MetodoPago(this.id, this.icono, this.titulo, this.color);
}

const _metodos = [
  _MetodoPago('transferencia', '🏦', 'Transferencia', AppColors.rojo),
  _MetodoPago('mercadopago', '💙', 'Mercado Pago', Color(0xFF009EE3)),
  _MetodoPago('tarjeta', '💳', 'Tarjeta', Color(0xFF1E293B)),
  _MetodoPago('efectivo', '💵', 'Efectivo', Color(0xFFD97706)),
  _MetodoPago('creditos', '🪙', 'Créditos', AppColors.verde),
];

/// Pantalla de pago. Al confirmar devuelve un [ResultadoPago] (método,
/// hora de retiro y, en efectivo, con cuánto paga) con Navigator.pop; si el
/// usuario vuelve atrás devuelve null (no se registra nada).
///
/// Mercado Pago es un cobro real: después de guardar el pedido se abre el
/// link de pago que arma el servidor (ver carrito_screen.dart y functions/).
/// El formulario de tarjeta sigue siendo una demo.
class PagoScreen extends StatefulWidget {
  final int total;

  const PagoScreen({super.key, required this.total});

  @override
  State<PagoScreen> createState() => _PagoScreenState();
}

class _PagoScreenState extends State<PagoScreen> {
  String _tipo = 'transferencia';
  bool _copiado = false;
  String? _horaRetiro; // null = lo antes posible
  late final List<String> _horarios = horariosDeRetiro(DateTime.now());
  final _pagaCon = TextEditingController();
  String? _errorEfectivo;

  // ---- solo para la simulación del formulario de tarjeta ----
  final _formTarjeta = GlobalKey<FormState>();
  final _numeroTarjeta = TextEditingController();
  final _nombreTarjeta = TextEditingController();
  final _vencimiento = TextEditingController();
  final _cvv = TextEditingController();

  @override
  void dispose() {
    _numeroTarjeta.dispose();
    _nombreTarjeta.dispose();
    _vencimiento.dispose();
    _cvv.dispose();
    _pagaCon.dispose();
    super.dispose();
  }

  Future<void> _copiarAlias() async {
    await Clipboard.setData(const ClipboardData(text: aliasPago));
    if (!mounted) return;
    setState(() => _copiado = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copiado = false);
  }

  bool get _alcanzanCreditos {
    final cantina = CantinaScope.read(context);
    return cantina.estaLogueado && cantina.saldoCreditos >= widget.total;
  }

  void _confirmar() {
    if (_tipo == 'tarjeta' && !_formTarjeta.currentState!.validate()) return;
    if (_tipo == 'creditos' && !_alcanzanCreditos) return;
    int? pagaCon;
    if (_tipo == 'efectivo') {
      pagaCon = int.tryParse(_pagaCon.text.trim());
      if (pagaCon == null || pagaCon < widget.total) {
        setState(() => _errorEfectivo = 'Poné con cuánto pagás (mínimo ${pesos(widget.total)})');
        return;
      }
    }
    // El pedido se guarda de verdad en Firebase recién en la pantalla
    // siguiente (carrito_screen.dart), que ya muestra su propio loading.
    Navigator.pop(
      context,
      ResultadoPago(metodo: _tipo, horaRetiro: _horaRetiro, pagaCon: pagaCon),
    );
  }

  String _textoBoton() => switch (_tipo) {
        'transferencia' => 'Ya transferí / Enviar pedido',
        'mercadopago' => 'Pagar con Mercado Pago',
        'creditos' => 'Pagar con créditos',
        'tarjeta' => 'Pagar con tarjeta',
        _ => 'Confirmar pedido en efectivo',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(title: const Text('💳 Abonar Pedido')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                children: [
                  const Text('Total a pagar',
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.gris)),
                  Text(
                    pesos(widget.total),
                    style: const TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      color: AppColors.rojo,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text('Elegí cómo pagar',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.6,
              children: [
                for (final m in _metodos) _TarjetaMetodo(
                  metodo: m,
                  seleccionado: _tipo == m.id,
                  onTap: () => setState(() {
                    _tipo = m.id;
                    _errorEfectivo = null;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 16),
            switch (_tipo) {
              'transferencia' => _PanelTransferencia(
                  total: widget.total,
                  copiado: _copiado,
                  onCopiar: _copiarAlias,
                ),
              'mercadopago' => const _PanelMercadoPago(),
              'creditos' => _PanelCreditos(
                  total: widget.total,
                  logueado: CantinaScope.of(context).estaLogueado,
                  saldo: CantinaScope.of(context).saldoCreditos,
                  onCargar: () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => const CreditosScreen())),
                  onIngresar: () => AuthScreen.mostrar(context),
                ),
              'tarjeta' => _PanelTarjeta(
                  formKey: _formTarjeta,
                  numero: _numeroTarjeta,
                  nombre: _nombreTarjeta,
                  vencimiento: _vencimiento,
                  cvv: _cvv,
                ),
              _ => _PanelEfectivo(
                  total: widget.total,
                  pagaCon: _pagaCon,
                  error: _errorEfectivo,
                ),
            },
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              value: _horaRetiro,
              decoration: const InputDecoration(
                labelText: '¿Cuándo lo retirás?',
                prefixIcon: Icon(Icons.schedule),
              ),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Lo antes posible')),
                for (final h in _horarios)
                  DropdownMenuItem<String?>(value: h, child: Text(h)),
              ],
              onChanged: (v) => setState(() => _horaRetiro = v),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _tipo == 'creditos' && !(CantinaScope.of(context).estaLogueado &&
                          CantinaScope.of(context).saldoCreditos >= widget.total)
                  ? null
                  : _confirmar,
              child: Text(_textoBoton()),
            ),
          ],
        ),
      );
  }
}

class _TarjetaMetodo extends StatelessWidget {
  final _MetodoPago metodo;
  final bool seleccionado;
  final VoidCallback? onTap;

  const _TarjetaMetodo({required this.metodo, required this.seleccionado, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: seleccionado ? metodo.color.withValues(alpha: 0.10) : Colors.white,
          border: Border.all(
            color: seleccionado ? metodo.color : Colors.grey.shade300,
            width: seleccionado ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Text(metodo.icono, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                metodo.titulo,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (seleccionado) Icon(Icons.check_circle, color: metodo.color, size: 18),
          ],
        ),
      ),
    );
  }
}

class _PanelTransferencia extends StatelessWidget {
  final int total;
  final bool copiado;
  final VoidCallback onCopiar;

  const _PanelTransferencia({required this.total, required this.copiado, required this.onCopiar});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            children: [
              QrImageView(
                data: 'Alias:$aliasPago Monto:$total',
                size: 180,
                backgroundColor: Colors.white,
              ),
              const SizedBox(height: 6),
              const Text(
                'Escaneá desde Mercado Pago, Naranja X o tu banco',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.gris),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ALIAS MERCADO PAGO / CBU',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.gris,
                        letterSpacing: 0.5,
                      ),
                    ),
                    Text(aliasPago, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.texto,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                onPressed: onCopiar,
                child: Text(copiado ? '¡Copiado! ✓' : 'Copiar'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PanelCreditos extends StatelessWidget {
  final int total;
  final int saldo;
  final bool logueado;
  final VoidCallback onCargar;
  final VoidCallback onIngresar;

  const _PanelCreditos({
    required this.total,
    required this.saldo,
    required this.logueado,
    required this.onCargar,
    required this.onIngresar,
  });

  @override
  Widget build(BuildContext context) {
    const verdeOscuro = Color(0xFF064E3B);
    final alcanza = logueado && saldo >= total;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.verdeClaro,
        border: Border.all(color: const Color(0xFFA7F3D0)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Text('🪙', style: TextStyle(fontSize: 32)),
          const SizedBox(height: 6),
          if (!logueado) ...[
            const Text('Necesitás una cuenta',
                style: TextStyle(fontWeight: FontWeight.w900, color: verdeOscuro, fontSize: 16)),
            const SizedBox(height: 4),
            const Text(
              'Los créditos se guardan en tu cuenta. Creala gratis y pedile a tus papás que te carguen.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: verdeOscuro),
            ),
            const SizedBox(height: 10),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.verde),
              onPressed: onIngresar,
              child: const Text('  Crear cuenta / Ingresar  '),
            ),
          ] else ...[
            Text('Tu saldo: ${pesos(saldo)}',
                style: const TextStyle(fontWeight: FontWeight.w900, color: verdeOscuro, fontSize: 18)),
            const SizedBox(height: 4),
            if (alcanza)
              Text('Después de este pedido te quedan ${pesos(saldo - total)}.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, color: verdeOscuro))
            else ...[
              Text('Te faltan ${pesos(total - saldo)} para este pedido.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 14, color: AppColors.rojo, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.verde),
                onPressed: onCargar,
                icon: const Icon(Icons.add_circle_outline),
                label: const Text('Cargar créditos'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _PanelMercadoPago extends StatelessWidget {
  const _PanelMercadoPago();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF9FF),
        border: Border.all(color: const Color(0xFFBEE7FD)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Column(
        children: [
          Text('💙', style: TextStyle(fontSize: 32)),
          SizedBox(height: 6),
          Text('Pagás con Mercado Pago',
              style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF00527A))),
          SizedBox(height: 4),
          Text(
            'Te llevamos a Mercado Pago para pagar con dinero en cuenta, tarjeta guardada o débito. '
            'Cuando se acredita, tu pedido queda pagado solo y la vendedora lo ve al instante.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Color(0xFF00527A)),
          ),
        ],
      ),
    );
  }
}

class _PanelTarjeta extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final TextEditingController numero;
  final TextEditingController nombre;
  final TextEditingController vencimiento;
  final TextEditingController cvv;

  const _PanelTarjeta({
    required this.formKey,
    required this.numero,
    required this.nombre,
    required this.vencimiento,
    required this.cvv,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('💳 Datos de la tarjeta',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
            const SizedBox(height: 12),
            TextFormField(
              controller: numero,
              keyboardType: TextInputType.number,
              maxLength: 19,
              decoration: const InputDecoration(
                labelText: 'Número de tarjeta',
                counterText: '',
                hintText: '1234 5678 9012 3456',
              ),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                _EspaciadorTarjeta(),
              ],
              validator: (v) {
                final limpio = (v ?? '').replaceAll(' ', '');
                if (limpio.length < 15) return 'Número inválido';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: nombre,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Nombre y apellido (como figura)'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Ingresá el nombre' : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: vencimiento,
                    keyboardType: TextInputType.number,
                    maxLength: 5,
                    decoration: const InputDecoration(labelText: 'MM/AA', counterText: ''),
                    inputFormatters: [_FormateadorVencimiento()],
                    validator: (v) {
                      if (!RegExp(r'^\d{2}/\d{2}$').hasMatch(v ?? '')) return 'MM/AA';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: cvv,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'CVV', counterText: ''),
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    validator: (v) => (v == null || v.length < 3) ? 'CVV inválido' : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              '🔒 Estos datos no se envían a ningún servidor: esta pantalla es una demo.',
              style: TextStyle(fontSize: 11, color: AppColors.gris),
            ),
          ],
        ),
      ),
    );
  }
}

class _PanelEfectivo extends StatelessWidget {
  final int total;
  final TextEditingController pagaCon;
  final String? error;

  const _PanelEfectivo({required this.total, required this.pagaCon, this.error});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        border: Border.all(color: const Color(0xFFFDE68A)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Text('🏬', style: TextStyle(fontSize: 32)),
          const SizedBox(height: 6),
          const Text('Pago en Mostrador',
              style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF78350F))),
          const SizedBox(height: 4),
          Text(
            'Abonás ${pesos(total)} en efectivo directamente al retirar tu pedido en la cantina.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: Color(0xFF92400E)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: pagaCon,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: '¿Con cuánto efectivo pagás?',
              prefixText: '\$ ',
              errorText: error,
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          ListenableBuilder(
            listenable: pagaCon,
            builder: (context, _) {
              final valor = int.tryParse(pagaCon.text);
              if (valor == null || valor < total) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Te llevás ${pesos(valor - total)} de vuelto',
                  style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF92400E)),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Agrupa el número de tarjeta de a 4 dígitos mientras se escribe: 1234 5678 ...
class _EspaciadorTarjeta extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digitos = newValue.text.replaceAll(' ', '');
    final buffer = StringBuffer();
    for (var i = 0; i < digitos.length; i++) {
      if (i != 0 && i % 4 == 0) buffer.write(' ');
      buffer.write(digitos[i]);
    }
    return TextEditingValue(
      text: buffer.toString(),
      selection: TextSelection.collapsed(offset: buffer.length),
    );
  }
}

/// Formatea el vencimiento como MM/AA mientras se escribe.
class _FormateadorVencimiento extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digitos = newValue.text.replaceAll('/', '').replaceAll(RegExp(r'\D'), '');
    final recortado = digitos.length > 4 ? digitos.substring(0, 4) : digitos;
    final texto = recortado.length > 2
        ? '${recortado.substring(0, 2)}/${recortado.substring(2)}'
        : recortado;
    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}
