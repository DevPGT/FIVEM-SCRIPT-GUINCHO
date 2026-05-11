# 🚛 CFBR Guincho — App Guincho + Job Guincheiro

> **Decreto Nº 014** — Documento Constitucional CFBR v4.0
> Sistema completo de **serviço de guincho on-demand** para servidores **FiveM QBOX**
> com app NPWD nativo, multiplicador 10× anti-NPC e missões NPC dinâmicas.

---

## ✨ Recursos

| Recurso | Descrição |
|---|---|
| 📱 **App NPWD nativo** | Dois perfis (Cliente / Guincheiro) com base no job |
| 💰 **Multiplier 10× anti-NPC** | Atender player paga 10× o valor base — Decreto Nº 008 |
| 🤖 **Missões NPC dinâmicas** | Carros abandonados spawnam para guincheiros online ociosos |
| ⭐ **Sistema de avaliação** | 1–5 estrelas; média visível para clientes |
| 🎯 **Matching geográfico** | Notifica até 3 guincheiros mais próximos por chamada |
| 🔁 **Fallback NPC oficial** | Se ninguém aceitar em 3 rodadas, NPC assume |
| 🔒 **Server-authoritative** | Todo pagamento/validação no server — anti-cheat |
| 🛠️ **`ox_target`** | Anexar/desanexar veículos no flatbed |

---

## 📦 Stack obrigatória

- [`qbx_core`](https://github.com/Qbox-project/qbx_core) (QBOX)
- [`oxmysql`](https://github.com/overextended/oxmysql)
- [`ox_lib`](https://github.com/overextended/ox_lib)
- [`ox_target`](https://github.com/overextended/ox_target)
- [`npwd`](https://github.com/project-error/npwd)

---

## 🚀 Instalação

1. **Clonar para `resources/`:**
   ```sh
   cd resources/[cfbr]
   git clone https://github.com/DevPGT/FIVEM-SCRIPT-GUINCHO cfbr_guincho
   ```

2. **Importar o schema do banco:**
   ```sh
   mysql -u <user> -p <db> < cfbr_guincho/sql/install.sql
   ```

3. **Cadastrar o job no `qbx_core`** — em `qbx_core/shared/jobs.lua`:
   ```lua
   ['guincheiro'] = {
       label = 'Guincheiro',
       type = 'leisure',
       defaultDuty = true,
       offDutyPay = false,
       grades = {
           [0] = { name = 'Aspirante',   payment = 50  },
           [1] = { name = 'Padrão',      payment = 75  },
           [2] = { name = 'Veterano',    payment = 100 },
           [3] = { name = 'Master',      payment = 150, isboss = true },
       },
   },
   ```

4. **Adicionar ao `server.cfg`** (DEPOIS do qbx_core, ox_lib, oxmysql, npwd, ox_target):
   ```
   ensure cfbr_guincho
   ```

5. **Reiniciar o servidor.**
   No console deve aparecer: `^2[CFBR Guincho]^7 Sistema iniciado — Decreto Nº 014 carregado. 🚛`

---

## ⚙️ Configuração

Toda a configuração fica em **`config.lua`** — nada hardcoded fora dele.

### Preços (R$/km base — NPC)
```lua
Config.Prices = {
    light  = 5,   -- carros populares
    medium = 7,   -- SUV, picape
    heavy  = 12,  -- truck, exótico
}
Config.PlayerMultiplier = 10  -- ⚠️ NÃO ALTERAR (cláusula irrevogável Decreto Nº 008)
```

### Missões NPC
```lua
Config.NPCMissions = {
    maxConcurrent = 10,
    perPlayerCap  = 1,
    despawnTime   = 30 * 60 * 1000,  -- 30 min
    spawnInterval = 60 * 1000,       -- 1 min
}
```

### Spawn points / destinos
Edite `Config.NPCSpawnPoints` e `Config.DeliveryPoints` para pontos seguros
da SUA cidade (postos, lotes vazios, beirada de estrada — nunca meio da rua).

### Matching
```lua
Config.PlayerCall = {
    candidateLimit = 3,    -- guincheiros notificados por rodada
    acceptTimeout  = 30,   -- segundos
    maxRetries     = 3,    -- rodadas antes do NPC oficial assumir
}
```

---

## 🎮 Uso

### Para o **cliente** (qualquer cidadão):
1. Abrir o **NPWD** → app **Guincho C&F**
2. Toque em **"Selecionar destino no mapa"** → marque waypoint → confirmar
3. Confira estimativa → **SOLICITAR**
4. Acompanhe ETA em tempo real
5. Após entrega: avalie 1–5 estrelas

Atalho rápido (sem NPWD): comando `/guincho`.

### Para o **guincheiro** (com job ativo):
1. Use o **ox_target** no flatbed (dirija até o caminhão) → **Modo Profissional**
2. Toggle **🟢 ONLINE** → começa a receber missões NPC e chamadas player
3. Ao receber chamada: prompt **ACEITAR / RECUSAR** (30s)
4. GPS marca origem → use **"Anexar veículo próximo"** no ox_target
5. GPS marca destino → chegando, prompt **ENTREGAR**
6. Pagamento creditado no banco automaticamente

---

## 🔐 Comandos admin

Todos exigem ace **`cfbr.admin`**:

| Comando | Descrição |
|---|---|
| `/guincho_cancel <rideId>` | Cancela à força uma corrida ativa |
| `/guincho_drivers` | Lista guincheiros ativos no console |
| `/guincho_spawn_npc` | Força spawn de uma missão NPC |

---

## 📡 Exports

```lua
-- Server
exports.cfbr_guincho:isPlayerOnline(citizenid)   -- bool
exports.cfbr_guincho:getActiveDrivers()          -- list
exports.cfbr_guincho:forceCancelRide(rideId)     -- bool
```

---

## 🐛 Debug

Em `config.lua`:
```lua
Config.Debug = true
```
Logs aparecem no console com prefixo `[CFBR Guincho]`.

Veja também as tabelas do banco para auditoria:
- `cfbr_guincho_drivers` — estado dos guincheiros
- `cfbr_guincho_rides` — histórico completo
- `cfbr_guincho_npc_pool` — NPCs spawnados

---

## 🏛️ Arquitetura

```
cfbr_guincho/
├── fxmanifest.lua
├── config.lua            # Tudo ajustável aqui
├── shared/shared.lua     # Eventos, enums, helpers puros
├── server/
│   ├── database.lua      # Wrappers oxmysql (prepared statements)
│   ├── payments.lua      # Multiplier 10× anti-NPC
│   ├── npc_missions.lua  # Spawn/despawn de carros NPC
│   ├── jobs.lua          # Matching player↔guincheiro
│   └── main.lua          # NetEvents, exports, comandos admin
├── client/
│   ├── main.lua          # NUI bridge, ox_lib menus, ox_target
│   ├── vehicles.lua      # Attach/detach no flatbed
│   ├── blips.lua         # GPS markers
│   └── animations.lua    # Animações de gancho
├── npwd/
│   ├── manifest.json
│   ├── icon.png
│   └── src/
│       ├── App.tsx
│       ├── ClientView.tsx
│       ├── GuincheiroView.tsx
│       └── styles.css
└── sql/install.sql
```

---

## 🇧🇷 Princípios CFBR respeitados

- ✅ **Anti-P2W absoluto** — nada no Cash Shop dá vantagem de chamada/skip
- ✅ **Multiplier 10× anti-NPC** — irrevogável (Decreto Nº 008)
- ✅ **Trabalho dignifica** — pagamento mínimo R$ 10 por corrida; integração futura IRPF (Decreto Nº 010)
- ✅ **Caixa da Cidade** — diferença 9× entre o que cliente paga e o que guincheiro recebe sai do tesouro municipal (hook `cfbr_caixa:server:registerExpense`)

---

**Boa pista, dev. Os gearheads on na pista! 🇧🇷**

*— CFBR Carburados e Forjados Brasil*
