/*
 * src/GuincheiroView.tsx — Tela do perfil GUINCHEIRO (job ativo).
 * Toggle online/offline, ganhos do dia, chamadas e histórico.
 */

import React, { useEffect, useState } from 'react';

declare const GetParentResourceName: () => string;
async function fetchNui<T = any>(event: string, data?: any): Promise<T> {
  const res = await fetch(`https://${GetParentResourceName()}/${event}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(data ?? {}),
  });
  return (await res.json()) as T;
}

interface DashboardData {
  status: 'offline' | 'online' | 'busy';
  ratingAvg: number;
  totalRides: number;
  today: { total_earnings: number; player_rides: number; npc_rides: number };
  history: Array<{
    id: number; payment: number; distance_km: number;
    is_player_call: boolean | number; rating: number | null; status: string;
  }>;
}

interface CallOffer {
  rideId: number;
  clientName: string;
  origin: string;       // label opcional
  destination: string;  // label opcional
  distance: number;
  payment: number;
}

interface NPCMission {
  rideId: number;
  destLabel: string;
  distance: number;
  payment: number;
}

const GuincheiroView: React.FC = () => {
  const [data, setData] = useState<DashboardData | null>(null);
  const [offer, setOffer] = useState<CallOffer | null>(null);
  const [npc, setNpc] = useState<NPCMission | null>(null);

  const refresh = () => fetchNui<DashboardData>('cfbr_guincho:nui:getDashboard').then(setData);

  useEffect(() => {
    refresh();
    const handler = (e: MessageEvent) => {
      const { action, payload } = e.data || {};
      if (action === 'cfbr_guincho:dashboard') setData(payload as DashboardData);
      if (action === 'cfbr_guincho:offer')     setOffer(payload as CallOffer);
      if (action === 'cfbr_guincho:offer_end') setOffer(null);
      if (action === 'cfbr_guincho:npc_start') setNpc(payload as NPCMission);
      if (action === 'cfbr_guincho:npc_end')   setNpc(null);
    };
    window.addEventListener('message', handler);
    return () => window.removeEventListener('message', handler);
  }, []);

  const toggleStatus = () => {
    if (!data) return;
    const next = data.status === 'offline' ? 'online' : 'offline';
    fetchNui('cfbr_guincho:nui:setStatus', { status: next }).then(refresh);
  };
  const accept  = () => offer && fetchNui('cfbr_guincho:nui:accept',  { rideId: offer.rideId }).then(() => setOffer(null));
  const refuse  = () => offer && fetchNui('cfbr_guincho:nui:refuse',  { rideId: offer.rideId }).then(() => setOffer(null));

  if (!data) return <p>Carregando...</p>;

  return (
    <section className="cfbr-section">
      <h2>MODO PROFISSIONAL</h2>

      <div className="cfbr-row">
        <span>Status:</span>
        <button
          className={`cfbr-toggle ${data.status === 'online' ? 'on' : 'off'}`}
          onClick={toggleStatus}
        >
          {data.status === 'online' ? '🟢 ONLINE' : data.status === 'busy' ? '🟠 EM CORRIDA' : '⚪ OFFLINE'}
        </button>
      </div>

      <div className="cfbr-card">
        <p>Ganhos hoje: <strong>R$ {data.today.total_earnings}</strong></p>
        <p>Corridas: {data.today.player_rides} player + {data.today.npc_rides} NPC</p>
        <p>Avaliação: ⭐ {data.ratingAvg.toFixed(1)} ({data.totalRides})</p>
      </div>

      {offer && (
        <div className="cfbr-card cfbr-offer">
          <h3>📩 NOVA CHAMADA DE PLAYER!</h3>
          <p>Cliente: <strong>{offer.clientName}</strong></p>
          <p>Distância: {offer.distance.toFixed(1)} km</p>
          <p>💰 Pagamento: <strong>R$ {offer.payment}</strong> (10×)</p>
          <div className="cfbr-actions">
            <button className="cfbr-btn-primary" onClick={accept}>ACEITAR</button>
            <button className="cfbr-btn-secondary" onClick={refuse}>RECUSAR</button>
          </div>
        </div>
      )}

      {npc && !offer && (
        <div className="cfbr-card">
          <h3>📋 Missão NPC ativa</h3>
          <p>Destino: {npc.destLabel}</p>
          <p>Distância: {npc.distance.toFixed(1)} km</p>
          <p>R$ {npc.payment} ao concluir</p>
        </div>
      )}

      <h3>Histórico</h3>
      <ul className="cfbr-history">
        {data.history.slice(0, 10).map((h) => (
          <li key={h.id}>
            #{h.id} — R$ {h.payment} ({h.distance_km.toFixed(1)} km) —{' '}
            {h.is_player_call ? 'Player' : 'NPC'} — {h.status}
            {h.rating != null && ` — ⭐ ${h.rating}`}
          </li>
        ))}
      </ul>
    </section>
  );
};

export default GuincheiroView;
