import 'package:flutter/material.dart';

import '../models/producto.dart';
import '../providers/cantina_scope.dart';
import '../theme.dart';
import '../utils/formato.dart';
import 'pago_mercadopago_screen.dart';
import 'pago_screen.dart';
import 'ticket_screen.dart';

/// Flujo completo del pedido: carrito -> pago -> (Mercado Pago) -> ticket.
/// Se llama con un contexto que está DENTRO del MaterialApp (ej: el de HomeScreen).
Future<void> abrirCarrito(BuildContext context) async {
  final irAPagar = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.fondo,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    // Ocupa casi toda la pantalla para que el pedido se lea cómodo.
    builder: (_) => const FractionallySizedBox(heightFactor: 0.92, child: CarritoScreen()),
  );
  if (irAPagar != true || !context.mounted) return;

  final cantina = CantinaScope.read(context);
  final resultado = await Navigator.of(context).push<ResultadoPago>(
    MaterialPageRoute(builder: (_) => PagoScreen(total: cantina.totalCarrito)),
  );
  if (resultado == null || !context.mounted) return;

  // Pantalla de carga mientras se guarda el pedido de verdad en Firebase.
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );

  Pedido pedido;
  try {
    pedido = await cantina.confirmarPago(
      resultado.metodo,
      horaRetiro: resultado.horaRetiro,
      pagaCon: resultado.pagaCon,
    );
  } catch (_) {
    if (!context.mounted) return;
    Navigator.pop(context); // cierra el loading
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No se pudo enviar el pedido. Revisá tu conexión e intentá de nuevo.'),
      ),
    );
    return;
  }
  if (!context.mounted) return;

  // Créditos: el servidor descuenta el saldo y confirma el pedido.
  if (pedido.esCreditos) {
    try {
      await cantina.pagarConCreditos(pedido.id);
    } catch (e) {
      if (!context.mounted) return;
      Navigator.pop(context); // cierra el loading
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e is StateError
            ? 'No se cobró el pedido: ${e.message}'
            : 'No se pudo cobrar con créditos. Probá de nuevo.'),
      ));
      return;
    }
    pedido = Pedido(
      id: pedido.id,
      numero: pedido.numero,
      fecha: pedido.fecha,
      cliente: pedido.cliente,
      uid: pedido.uid,
      items: pedido.items,
      total: pedido.total,
      metodoPago: pedido.metodoPago,
      horaRetiro: pedido.horaRetiro,
      estadoPago: 'aprobado',
    );
    if (!context.mounted) return;
  }
  Navigator.pop(context); // cierra el loading

  // Mercado Pago: se abre el link de pago y se espera la confirmación.
  if (pedido.esMercadoPago) {
    final pagado = await Navigator.of(context).push<Pedido>(
      MaterialPageRoute(builder: (_) => PagoMercadoPagoScreen(pedido: pedido)),
    );
    if (!context.mounted) return;
    if (pagado == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Tu pedido ${turno(pedido.numero)} quedó guardado, pero el pago todavía no se acreditó.',
          ),
        ),
      );
      return;
    }
    pedido = pagado;
  }

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => TicketScreen(pedido: pedido),
  );
}

/// Contenido del carrito (se muestra como bottom sheet casi a pantalla completa).
class CarritoScreen extends StatelessWidget {
  const CarritoScreen({super.key});

  Future<void> _editarNota(BuildContext context, ItemCarrito item) async {
    final nueva = await showDialog<String>(
      context: context,
      builder: (_) => _DialogoNota(titulo: item.nombre, notaInicial: item.nota),
    );
    if (nueva != null && context.mounted) {
      CantinaScope.read(context).cambiarNota(item, nueva);
    }
  }

  Future<void> _confirmarVaciar(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Vaciar el carrito?'),
        content: const Text('Se van a quitar todos los productos de tu pedido.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Vaciar'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) CantinaScope.read(context).vaciarCarrito();
  }

  @override
  Widget build(BuildContext context) {
    final cantina = CantinaScope.of(context);
    final items = cantina.carrito;
    final unidades = cantina.cantidadTotal;

    return Column(
      children: [
        // ------------------------------------------------------------ encabezado
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 10, 12, 14),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.amarillo,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.shopping_bag, color: AppColors.texto, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Tu pedido',
                            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                        Text(
                          unidades == 0
                              ? 'Todavía no agregaste nada'
                              : unidades == 1
                                  ? '1 producto'
                                  : '$unidades productos',
                          style: const TextStyle(
                              fontSize: 15, color: AppColors.gris, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  if (items.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _confirmarVaciar(context),
                      style: TextButton.styleFrom(foregroundColor: AppColors.gris),
                      icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                      label: const Text('Vaciar', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  IconButton(
                    tooltip: 'Cerrar',
                    iconSize: 28,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ],
          ),
        ),

        // ---------------------------------------------------------------- lista
        Expanded(
          child: items.isEmpty
              ? const _CarritoVacio()
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, i) => _LineaCarrito(
                    item: items[i],
                    onEditarNota: () => _editarNota(context, items[i]),
                  ),
                ),
        ),

        // ------------------------------------------------------ total y botón
        if (items.isNotEmpty)
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            padding: EdgeInsets.fromLTRB(
                20, 16, 20, 16 + MediaQuery.of(context).padding.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Expanded(
                      child: Text('Total a pagar',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    ),
                    Text(
                      pesos(cantina.totalCarrito),
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: AppColors.rojo,
                        height: 1,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 58,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('Confirmar pedido'),
                        SizedBox(width: 10),
                        Icon(Icons.arrow_forward_rounded, size: 24),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CarritoVacio extends StatelessWidget {
  const _CarritoVacio();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                color: AppColors.amarillo.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: const Center(child: Text('🧺', style: TextStyle(fontSize: 54))),
            ),
            const SizedBox(height: 20),
            const Text('Tu carrito está vacío',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            const Text(
              'Elegí productos del menú y van a aparecer acá.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: AppColors.gris),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.rojo,
                side: const BorderSide(color: AppColors.rojo, width: 1.5),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              icon: const Icon(Icons.restaurant_menu),
              label: const Text('Ver el menú'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LineaCarrito extends StatelessWidget {
  final ItemCarrito item;
  final VoidCallback onEditarNota;

  const _LineaCarrito({required this.item, required this.onEditarNota});

  @override
  Widget build(BuildContext context) {
    final cantina = CantinaScope.read(context);
    final foto = item.bytesFoto;
    final respaldo = ColoredBox(
      color: item.esCombo ? AppColors.amarillo.withValues(alpha: 0.18) : Colors.grey.shade100,
      child: Center(child: Text(item.emoji, style: const TextStyle(fontSize: 36))),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: item.esCombo ? AppColors.amarillo.withValues(alpha: 0.7) : Colors.grey.shade200,
          width: item.esCombo ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 80,
                  height: 80,
                  child: foto != null
                      ? Image.memory(foto, fit: BoxFit.cover, errorBuilder: (_, _, _) => respaldo)
                      : item.imagenAsset != null
                          ? Image.asset(item.imagenAsset!, fit: BoxFit.cover, cacheWidth: 240)
                          : respaldo,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (item.esCombo)
                      Container(
                        margin: const EdgeInsets.only(bottom: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.amarillo,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text('COMBO',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                      ),
                    Text(
                      item.nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 17, height: 1.2),
                    ),
                    if (item.detalle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(item.detalle.join(' · '),
                          style: const TextStyle(fontSize: 14, color: AppColors.gris)),
                    ],
                    for (final o in item.opciones)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          o.precio > 0 ? '+ ${o.nombre}  (${pesos(o.precio)})' : '+ ${o.nombre}',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      '${pesos(item.precioUnitario)} c/u',
                      style: const TextStyle(fontSize: 14, color: AppColors.gris),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (item.nota.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                border: Border.all(color: const Color(0xFFFDE68A)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('📝 ${item.nota}',
                  style: const TextStyle(fontSize: 15, color: Color(0xFF92400E))),
            ),
          ],

          const SizedBox(height: 12),
          Row(
            children: [
              _Stepper(
                cantidad: item.cantidad,
                onRestar: () => cantina.decrementarCantidad(item),
                onSumar: () => cantina.sumarCantidad(item),
              ),
              const SizedBox(width: 8),
              if (!item.esCombo)
                Flexible(
                  child: TextButton.icon(
                    onPressed: onEditarNota,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.gris,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    icon: const Icon(Icons.edit_note, size: 22),
                    label: Text(
                      item.nota.isEmpty ? 'Aclaración' : 'Cambiar',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              const Spacer(),
              Text(
                pesos(item.subtotal),
                style: const TextStyle(
                    color: AppColors.rojo, fontWeight: FontWeight.w900, fontSize: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Control − cantidad + en forma de pastilla, con botones grandes para el dedo.
class _Stepper extends StatelessWidget {
  final int cantidad;
  final VoidCallback onRestar;
  final VoidCallback onSumar;

  const _Stepper({required this.cantidad, required this.onRestar, required this.onSumar});

  @override
  Widget build(BuildContext context) {
    Widget boton(IconData icono, String tooltip, VoidCallback onTap, {Color? color}) => Tooltip(
          message: tooltip,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(icono, size: 22, color: color ?? AppColors.texto),
            ),
          ),
        );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.fondo,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          cantidad == 1
              ? boton(Icons.delete_outline, 'Quitar', onRestar, color: AppColors.rojo)
              : boton(Icons.remove, 'Restar uno', onRestar),
          SizedBox(
            width: 30,
            child: Text('$cantidad',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          ),
          Material(
            color: AppColors.amarillo,
            shape: const CircleBorder(),
            child: boton(Icons.add, 'Sumar uno', onSumar),
          ),
        ],
      ),
    );
  }
}

/// Diálogo para escribir la aclaración de una línea del carrito. Es un
/// StatefulWidget para que el campo de texto se libere recién cuando el
/// diálogo terminó de cerrarse: si se libera antes (mientras todavía se ve la
/// animación de cierre), Flutter tira "Failed assertion: '_dependents.isEmpty'".
class _DialogoNota extends StatefulWidget {
  final String titulo;
  final String notaInicial;

  const _DialogoNota({required this.titulo, required this.notaInicial});

  @override
  State<_DialogoNota> createState() => _DialogoNotaState();
}

class _DialogoNotaState extends State<_DialogoNota> {
  late final TextEditingController _ctrl = TextEditingController(text: widget.notaInicial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Aclaración · ${widget.titulo}'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        maxLength: 140,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Ej: sin mayonesa, bien cocida…'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () => Navigator.pop(context, _ctrl.text),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
