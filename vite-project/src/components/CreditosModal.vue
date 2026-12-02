<script setup>
import { ref, computed, watch } from 'vue'
import { X, Coins, Loader2, Send, Copy, ExternalLink, ArrowDownLeft, ArrowUpRight, Clock, Check } from 'lucide-vue-next'
import { useCantina } from '../composables/useCantina.js'
import { CARGAS_SUGERIDAS, CARGA_MINIMA, CARGA_MAXIMA } from '../data/pedidos.js'

// "Mis créditos": saldo, historial y links de carga para que los papás
// paguen con su Mercado Pago o tarjeta, aunque el alumno no tenga MP.
const props = defineProps({
  mostrar: Boolean,
  // Mensaje al volver de pagar una carga (?carga=ID en la URL).
  aviso: { type: String, default: '' },
})
defineEmits(['cerrar', 'abrir-auth'])

const { usuario, movimientosCreditos, cargasCreditos, crearCargaCreditos } = useCantina()

const saldo = computed(() => Number(usuario.value?.creditos) || 0)
const pendientes = computed(() => cargasCreditos.value.filter((c) => c.estado === 'pendiente'))

const monto = ref(2000)
const montoLibre = ref('')
const generando = ref(false)
const error = ref('')
const linkNuevo = ref(null) // { initPoint, monto }
const copiado = ref('')

watch(() => props.mostrar, (abierto) => {
  if (abierto) {
    error.value = ''
    linkNuevo.value = null
    montoLibre.value = ''
    monto.value = 2000
  }
})

const montoElegido = computed(() => (montoLibre.value !== '' ? Math.trunc(Number(montoLibre.value)) : monto.value))

const pesos = (n) => `$${Number(n).toLocaleString('es-AR')}`
const fecha = (f) => f.toLocaleString('es-AR', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' })

async function generar() {
  error.value = ''
  const m = montoElegido.value
  if (!Number.isFinite(m) || m < CARGA_MINIMA || m > CARGA_MAXIMA) {
    error.value = `El monto tiene que ser entre ${pesos(CARGA_MINIMA)} y ${pesos(CARGA_MAXIMA)}`
    return
  }
  generando.value = true
  try {
    linkNuevo.value = await crearCargaCreditos(m)
  } catch (err) {
    error.value = err.message
  } finally {
    generando.value = false
  }
}

const mensajeWhatsApp = (link, m) =>
  `Hola! ¿Me cargás ${pesos(m)} de créditos para la cantina? Podés pagar con Mercado Pago o con tarjeta acá: ${link}`

function enviarWhatsApp(link, m) {
  window.open(`https://wa.me/?text=${encodeURIComponent(mensajeWhatsApp(link, m))}`, '_blank', 'noopener')
}

async function copiar(link, id) {
  try {
    await navigator.clipboard.writeText(link)
    copiado.value = id
    setTimeout(() => (copiado.value = ''), 2000)
  } catch {
    error.value = 'No se pudo copiar. Mantené apretado el link para copiarlo.'
  }
}
</script>

<template>
  <div v-if="mostrar" class="fixed inset-0 z-50 flex items-end sm:items-center justify-center sm:p-4 bg-slate-900/60 backdrop-blur-xs">
    <div class="bg-slate-50 w-full sm:max-w-lg rounded-t-3xl sm:rounded-3xl hoja-movil max-h-[94dvh] flex flex-col pb-seguro sm:pb-0 shadow-2xl overflow-hidden">

      <!-- Encabezado con saldo -->
      <div class="bg-emerald-600 text-white p-6 relative shrink-0">
        <button
          @click="$emit('cerrar')"
          class="absolute top-4 right-4 w-8 h-8 rounded-full bg-white/20 hover:bg-white/30 flex items-center justify-center cursor-pointer"
          aria-label="Cerrar"
        >
          <X :size="16" />
        </button>
        <p class="text-sm font-bold text-emerald-100 flex items-center gap-1.5"><Coins :size="16" /> Mis créditos</p>
        <p class="text-4xl font-black mt-1">{{ pesos(saldo) }}</p>
        <p class="text-xs text-emerald-100 font-medium mt-1">Usalos como método de pago en tus pedidos.</p>
      </div>

      <div class="p-5 overflow-y-auto space-y-5">
        <p v-if="aviso" class="text-sm font-bold text-emerald-800 bg-emerald-50 border border-emerald-200 rounded-xl p-3">{{ aviso }}</p>

        <!-- Sin cuenta -->
        <div v-if="!usuario" class="text-center py-6 space-y-3">
          <p class="text-sm font-bold text-slate-700">Para tener créditos necesitás una cuenta.</p>
          <button @click="$emit('abrir-auth')" class="bg-sb-red hover:bg-red-700 text-white font-black text-sm px-5 py-2.5 rounded-xl cursor-pointer">
            Crear cuenta / Ingresar
          </button>
        </div>

        <template v-else>
          <!-- Cargar -->
          <section class="bg-white rounded-2xl border border-slate-200 p-4 space-y-3">
            <h3 class="font-black text-slate-900">Cargar créditos</h3>
            <p class="text-xs text-slate-500 font-medium">
              Generá un link y mandáselo a tus papás: lo pagan con su Mercado Pago o con tarjeta, y los créditos aparecen solos en tu cuenta.
              Si prefieren pagar en efectivo, la vendedora te los carga en la cantina.
            </p>

            <template v-if="!linkNuevo">
              <div class="grid grid-cols-4 gap-2">
                <button
                  v-for="m in CARGAS_SUGERIDAS"
                  :key="m"
                  @click="monto = m; montoLibre = ''"
                  class="py-2.5 rounded-xl text-sm font-black border cursor-pointer transition-colors"
                  :class="montoLibre === '' && monto === m ? 'bg-emerald-600 border-emerald-600 text-white' : 'bg-white border-slate-200 text-slate-700 hover:bg-slate-50'"
                >
                  {{ pesos(m) }}
                </button>
              </div>
              <input
                v-model="montoLibre"
                type="number"
                :min="CARGA_MINIMA"
                :max="CARGA_MAXIMA"
                placeholder="Otro monto"
                class="w-full px-3.5 py-2.5 rounded-xl border border-slate-300 text-sm font-bold focus:outline-none focus:ring-2 focus:ring-emerald-500"
              />
              <button
                @click="generar"
                :disabled="generando"
                class="w-full bg-emerald-600 hover:bg-emerald-700 disabled:opacity-50 text-white font-black py-3 rounded-xl text-sm flex items-center justify-center gap-2 cursor-pointer"
              >
                <Loader2 v-if="generando" :size="16" class="animate-spin" />
                Generar link de {{ Number.isFinite(montoElegido) ? pesos(montoElegido) : '' }}
              </button>
            </template>

            <div v-else class="space-y-2">
              <p class="text-sm font-bold text-emerald-800 flex items-center gap-1.5"><Check :size="16" /> Link de {{ pesos(linkNuevo.monto) }} listo</p>
              <button @click="enviarWhatsApp(linkNuevo.initPoint, linkNuevo.monto)" class="w-full bg-[#25D366] hover:brightness-95 text-white font-black py-3 rounded-xl text-sm flex items-center justify-center gap-2 cursor-pointer">
                <Send :size="16" /> Mandarlo por WhatsApp
              </button>
              <div class="grid grid-cols-2 gap-2">
                <button @click="copiar(linkNuevo.initPoint, 'nuevo')" class="bg-white border border-slate-200 hover:bg-slate-50 font-bold py-2.5 rounded-xl text-xs flex items-center justify-center gap-1.5 cursor-pointer">
                  <Check v-if="copiado === 'nuevo'" :size="14" /><Copy v-else :size="14" /> {{ copiado === 'nuevo' ? 'Copiado' : 'Copiar link' }}
                </button>
                <a :href="linkNuevo.initPoint" target="_blank" rel="noopener" class="bg-white border border-slate-200 hover:bg-slate-50 font-bold py-2.5 rounded-xl text-xs flex items-center justify-center gap-1.5">
                  <ExternalLink :size="14" /> Pagarlo acá
                </a>
              </div>
              <button @click="linkNuevo = null" class="text-xs font-bold text-slate-500 hover:text-slate-800 cursor-pointer">Generar otro</button>
            </div>

            <p v-if="error" class="text-xs font-bold text-sb-red">{{ error }}</p>
          </section>

          <!-- Links sin pagar -->
          <section v-if="pendientes.length" class="space-y-2">
            <h3 class="text-xs font-black text-slate-500 uppercase tracking-wide">Esperando el pago</h3>
            <div v-for="c in pendientes" :key="c.id" class="bg-white rounded-xl border border-slate-200 p-3 flex items-center gap-3">
              <Clock :size="18" class="text-amber-500 shrink-0" />
              <div class="flex-1 min-w-0">
                <p class="text-sm font-black text-slate-900">{{ pesos(c.monto) }}</p>
                <p class="text-[11px] text-slate-500 font-bold">{{ fecha(c.fecha) }}</p>
              </div>
              <button @click="enviarWhatsApp(c.initPoint, c.monto)" class="text-xs font-bold text-emerald-700 hover:underline cursor-pointer">Reenviar</button>
              <button @click="copiar(c.initPoint, c.id)" class="text-xs font-bold text-slate-600 hover:underline cursor-pointer">
                {{ copiado === c.id ? 'Copiado' : 'Copiar' }}
              </button>
            </div>
          </section>

          <!-- Historial -->
          <section class="space-y-2">
            <h3 class="text-xs font-black text-slate-500 uppercase tracking-wide">Movimientos</h3>
            <p v-if="!movimientosCreditos.length" class="text-sm text-slate-400 font-bold text-center py-4">Todavía no hay movimientos.</p>
            <div v-for="m in movimientosCreditos" :key="m.id" class="bg-white rounded-xl border border-slate-200 p-3 flex items-center gap-3">
              <div
                class="w-9 h-9 rounded-full flex items-center justify-center shrink-0"
                :class="m.monto > 0 ? 'bg-emerald-50 text-emerald-600' : 'bg-red-50 text-sb-red'"
              >
                <ArrowDownLeft v-if="m.monto > 0" :size="16" />
                <ArrowUpRight v-else :size="16" />
              </div>
              <div class="flex-1 min-w-0">
                <p class="text-sm font-bold text-slate-900 truncate">{{ m.detalle }}</p>
                <p class="text-[11px] text-slate-500 font-bold">{{ fecha(m.fecha) }}<span v-if="m.por"> · {{ m.por }}</span></p>
              </div>
              <span class="text-sm font-black" :class="m.monto > 0 ? 'text-emerald-700' : 'text-sb-red'">
                {{ m.monto > 0 ? '+' : '−' }}{{ pesos(Math.abs(m.monto)) }}
              </span>
            </div>
          </section>
        </template>
      </div>
    </div>
  </div>
</template>
