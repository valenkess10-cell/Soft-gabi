import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/producto.dart';
import '../providers/cantina_scope.dart';
import '../theme.dart';
import '../utils/formato.dart';
import '../utils/pedidos_util.dart';
import 'auth_screen.dart';

/// "Mis créditos": saldo, historial y links de carga para que los papás
/// paguen con su Mercado Pago o tarjeta, aunque el alumno no tenga MP.
class CreditosScreen extends StatefulWidget {
  const CreditosScreen({super.key});

  @override
  State<CreditosScreen> createState() => _CreditosScreenState();
}

class _CreditosScreenState extends State<CreditosScreen> {
  int _monto = 2000;
  final _montoLibre = TextEditingController();
  bool _generando = false;
  String? _error;
  ({String link, int monto})? _linkNuevo;

  @override
  void dispose() {
    _montoLibre.dispose();
    super.dispose();
  }

  int? get _montoElegido =>
      _montoLibre.text.trim().isEmpty ? _monto : int.tryParse(_montoLibre.text.trim());

  Future<void> _generar() async {
    final m = _montoElegido;
    if (m == null || m < cargaMinima || m > cargaMaxima) {
      setState(() => _error = 'El monto tiene que ser entre ${pesos(cargaMinima)} y ${pesos(cargaMaxima)}');
      return;
    }
    setState(() {
      _generando = true;
      _error = null;
    });
    try {
      final link = await CantinaScope.read(context).crearCargaCreditos(m);
      if (mounted) setState(() => _linkNuevo = (link: link, monto: m));
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo generar el link. Probá de nuevo.');
    }
    if (mounted) setState(() => _generando = false);
  }

  Future<void> _whatsApp(String link, int monto) async {
    final texto = 'Hola! ¿Me cargás ${pesos(monto)} de créditos para la cantina? '
        'Podés pagar con Mercado Pago o con tarjeta acá: $link';
    final ok = await launchUrl(
      Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texto)}'),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) _copiar(link);
  }

  Future<void> _copiar(String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Link copiado. Pegalo en un mensaje a tus papás.')));
  }

  @override
  Widget build(BuildContext context) {
    final cantina = CantinaScope.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('🪙 Mis créditos')),
      body: !cantina.estaLogueado
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('🪙', style: TextStyle(fontSize: 56)),
                    const SizedBox(height: 12),
                    const Text('Para tener créditos necesitás una cuenta',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => AuthScreen.mostrar(context),
                      child: const Text('  Crear cuenta / Ingresar  '),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ------------------------------------------------- saldo
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: AppColors.verde,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Tu saldo',
                          style: TextStyle(
                              color: Color(0xFFD1FAE5), fontWeight: FontWeight.w700, fontSize: 15)),
                      Text(pesos(cantina.saldoCreditos),
                          style: const TextStyle(
                              color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900)),
                      const Text('Usalos como método de pago en tus pedidos.',
                          style: TextStyle(color: Color(0xFFD1FAE5), fontSize: 14)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ------------------------------------------------- cargar
                _Tarjeta(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Cargar créditos',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      const Text(
                        'Generá un link y mandáselo a tus papás: lo pagan con su Mercado Pago o con '
                        'tarjeta, y los créditos aparecen solos. Si prefieren pagar en efectivo, '
                        'la vendedora te los carga en la cantina.',
                        style: TextStyle(fontSize: 14, color: AppColors.gris),
                      ),
                      const SizedBox(height: 14),
                      if (_linkNuevo == null) ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final m in cargasSugeridas)
                              ChoiceChip(
                                label: Text(pesos(m),
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                                selected: _montoLibre.text.isEmpty && _monto == m,
                                selectedColor: AppColors.verdeClaro,
                                showCheckmark: false,
                                onSelected: (_) => setState(() {
                                  _monto = m;
                                  _montoLibre.clear();
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _montoLibre,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(labelText: 'Otro monto', prefixText: '\$ '),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: AppColors.verde),
                          onPressed: _generando ? null : _generar,
                          child: _generando
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : Text('Generar link de ${pesos(_montoElegido ?? 0)}',
                                  style: const TextStyle(fontSize: 16)),
                        ),
                      ] else ...[
                        Text('✅ Link de ${pesos(_linkNuevo!.monto)} listo',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.verde)),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366)),
                          onPressed: () => _whatsApp(_linkNuevo!.link, _linkNuevo!.monto),
                          icon: const Icon(Icons.send),
                          label: const Text('Mandarlo por WhatsApp', style: TextStyle(fontSize: 16)),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _copiar(_linkNuevo!.link),
                                icon: const Icon(Icons.copy, size: 18),
                                label: const Text('Copiar link'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => launchUrl(Uri.parse(_linkNuevo!.link),
                                    mode: LaunchMode.externalApplication),
                                icon: const Icon(Icons.open_in_new, size: 18),
                                label: const Text('Pagar acá'),
                              ),
                            ),
                          ],
                        ),
                        TextButton(
                          onPressed: () => setState(() => _linkNuevo = null),
                          child: const Text('Generar otro'),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(_error!,
                            style: const TextStyle(color: AppColors.rojo, fontWeight: FontWeight.w700)),
                      ],
                    ],
                  ),
                ),

                // ---------------------------------------- links sin pagar
                if (cantina.cargasPendientes.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const _Titulo('ESPERANDO EL PAGO'),
                  for (final c in cantina.cargasPendientes)
                    _Tarjeta(
                      margen: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.schedule, color: Color(0xFFD97706)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(pesos(c.monto),
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                                Text(fechaHora(c.fecha),
                                    style: const TextStyle(fontSize: 12, color: AppColors.gris)),
                              ],
                            ),
                          ),
                          TextButton(onPressed: () => _whatsApp(c.initPoint, c.monto), child: const Text('Reenviar')),
                          IconButton(
                            tooltip: 'Copiar link',
                            onPressed: () => _copiar(c.initPoint),
                            icon: const Icon(Icons.copy, size: 20),
                          ),
                        ],
                      ),
                    ),
                ],

                // ------------------------------------------------ historial
                const SizedBox(height: 20),
                const _Titulo('MOVIMIENTOS'),
                if (cantina.movimientosCreditos.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text('Todavía no hay movimientos.',
                          style: TextStyle(color: AppColors.gris, fontWeight: FontWeight.w700)),
                    ),
                  )
                else
                  for (final m in cantina.movimientosCreditos) _FilaMovimiento(m),
              ],
            ),
    );
  }
}

class _Titulo extends StatelessWidget {
  final String texto;
  const _Titulo(this.texto);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 4),
        child: Text(texto,
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w900, color: AppColors.gris, letterSpacing: 0.6)),
      );
}

class _Tarjeta extends StatelessWidget {
  final Widget child;
  final EdgeInsets margen;
  const _Tarjeta({required this.child, this.margen = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) => Container(
        margin: margen,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: child,
      );
}

class _FilaMovimiento extends StatelessWidget {
  final MovimientoCredito m;
  const _FilaMovimiento(this.m);

  @override
  Widget build(BuildContext context) {
    final entra = m.monto > 0;
    return _Tarjeta(
      margen: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: entra ? AppColors.verdeClaro : const Color(0xFFFEE2E2),
            child: Icon(entra ? Icons.south_west : Icons.north_east,
                color: entra ? AppColors.verde : AppColors.rojo, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.detalle, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                Text([fechaHora(m.fecha), if (m.por != null) m.por!].join(' · '),
                    style: const TextStyle(fontSize: 12, color: AppColors.gris)),
              ],
            ),
          ),
          Text(
            '${entra ? '+' : '−'}${pesos(m.monto.abs())}',
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w900, color: entra ? AppColors.verde : AppColors.rojo),
          ),
        ],
      ),
    );
  }
}
