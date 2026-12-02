<script setup>
import { ref, computed } from 'vue'
import { Coins, Search, Loader2, Check } from 'lucide-vue-next'
import { useCantina } from '../composables/useCantina.js'

// La vendedora suma créditos a un alumno cuando los papás pagan en efectivo
// (o corrige un saldo con un monto negativo). Lo hace el servidor.
const { usuariosRegistrados, ajustarCreditos } = useCantina()

const busqueda = ref('')
const elegidoUid = ref(null)
const monto = ref('')
const nota = ref('')
const guardando = ref(false)
const error = ref('')
const exito = ref('')

const alumnos = computed(() => usuariosRegistrados.value.filter((u) => u.rol !== 'vendedora' && u.rol !== 'master'))

const resultados = computed(() => {
  const q = busqueda.value.trim().toLowerCase()
  if (!q) return []
  return alumnos.value
    .filter((u) => (u.nombre ?? '').toLowerCase().includes(q) || (u.email ?? '').toLowerCase().includes(q))
    .slice(0, 6)
})

const elegido = computed(() => alumnos.value.find((u) => u.uid === elegidoUid.value) ?? null)
const pesos = (n) => `$${Number(n || 0).toLocaleString('es-AR')}`

function elegir(u) {
  elegidoUid.value = u.uid
  busqueda.value = ''
  error.value = ''
  exito.value = ''
}

async function cargar() {
  error.value = ''
  exito.value = ''
  const m = Math.trunc(Number(monto.value))
  if (!elegido.value) return (error.value = 'Elegí un alumno')
  if (!m) return (error.value = 'Poné un monto (negativo para descontar)')
  guardando.value = true
  try {
    const { saldo } = await ajustarCreditos(elegido.value.uid, m, nota.value)
    exito.value = `${m > 0 ? 'Cargaste' : 'Descontaste'} ${pesos(Math.abs(m))}. Nuevo saldo: ${pesos(saldo)}`
    monto.value = ''
    nota.value = ''
  } catch (err) {
    error.value = err.message
  } finally {
    guardando.value = false
  }
}
</script>

<template>
  <div class="bg-white rounded-3xl border border-slate-200 shadow-xs overflow-hidden">
    <div class="p-5 border-b border-slate-100 bg-emerald-50/60">
      <h2 class="text-lg font-black text-slate-900 flex items-center gap-2"><Coins :size="18" class="text-emerald-600" /> Cargar créditos</h2>
      <p class="text-xs font-bold text-slate-500 mt-0.5">Cuando los papás pagan en efectivo en la cantina.</p>
    </div>

    <div class="p-4 space-y-3">
      <div class="relative">
        <Search :size="14" class="absolute left-3 top-1/2 -translate-y-1/2 text-slate-400" />
        <input
          v-model="busqueda"
          type="search"
          placeholder="Buscar alumno por nombre o email"
          class="w-full pl-9 pr-3 py-2.5 rounded-xl border border-slate-300 text-sm focus:outline-none focus:ring-2 focus:ring-emerald-500"
        />
        <div v-if="resultados.length" class="absolute z-10 left-0 right-0 mt-1 bg-white border border-slate-200 rounded-xl shadow-lg overflow-hidden">
          <button
            v-for="u in resultados"
            :key="u.uid"
            @click="elegir(u)"
            class="w-full text-left px-3 py-2 hover:bg-slate-50 flex items-center justify-between gap-2 cursor-pointer"
          >
            <span class="min-w-0">
              <span class="block text-sm font-bold text-slate-900 truncate">{{ u.nombre }}</span>
              <span class="block text-[11px] text-slate-500 truncate">{{ u.email }}</span>
            </span>
            <span class="text-xs font-black text-emerald-700 shrink-0">{{ pesos(u.creditos) }}</span>
          </button>
        </div>
        <p v-else-if="busqueda.trim()" class="text-xs text-slate-400 font-bold mt-1.5">No hay alumnos con ese nombre.</p>
      </div>

      <div v-if="elegido" class="bg-slate-50 border border-slate-200 rounded-xl p-3 flex items-center justify-between gap-2">
        <div class="min-w-0">
          <p class="text-sm font-black text-slate-900 truncate">{{ elegido.nombre }}</p>
          <p class="text-[11px] text-slate-500 truncate">{{ elegido.email }}</p>
        </div>
        <div class="text-right shrink-0">
          <p class="text-[10px] font-bold text-slate-500 uppercase">Saldo</p>
          <p class="text-lg font-black text-emerald-700">{{ pesos(elegido.creditos) }}</p>
        </div>
      </div>

      <div class="grid grid-cols-[minmax(0,1fr)_minmax(0,1.4fr)] gap-2">
        <input
          v-model="monto"
          type="number"
          placeholder="Monto $"
          class="px-3 py-2.5 rounded-xl border border-slate-300 text-sm font-bold focus:outline-none focus:ring-2 focus:ring-emerald-500"
        />
        <input
          v-model="nota"
          maxlength="120"
          placeholder="Nota (opcional)"
          class="px-3 py-2.5 rounded-xl border border-slate-300 text-sm focus:outline-none focus:ring-2 focus:ring-emerald-500"
        />
      </div>

      <button
        @click="cargar"
        :disabled="guardando || !elegido"
        class="w-full bg-emerald-600 hover:bg-emerald-700 disabled:opacity-40 text-white font-black py-2.5 rounded-xl text-sm flex items-center justify-center gap-2 cursor-pointer"
      >
        <Loader2 v-if="guardando" :size="16" class="animate-spin" />
        Cargar créditos
      </button>
      <p class="text-[11px] text-slate-400 font-medium">Para descontar (por un error), poné el monto en negativo, por ejemplo −500.</p>
      <p v-if="error" class="text-xs font-bold text-sb-red">{{ error }}</p>
      <p v-if="exito" class="text-xs font-bold text-emerald-700 flex items-center gap-1"><Check :size="14" /> {{ exito }}</p>
    </div>
  </div>
</template>
