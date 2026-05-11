/*
 * src/ClientView.tsx — Tela do perfil CLIENTE (qualquer cidadão).
 * Permite solicitar guincho, acompanhar status e cancelar.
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

interface Estimate {
  distanceKm: number;
  price: number;
  onlineDrivers: number;
}

interface RideStatus {
  rideId: number | null;
  phase: 'idle' | 'searching' | 'on_the_way' | 'in_route' | 'completed' | 'cancelled';
  driverName?: string;
  etaMin?: number;
}

const ClientView: React.FC = () => {
  const [estimate, setEstimate] = useState<Estimate | null>(null);
  const [ride, setRide] = useState<RideStatus>({ rideId: null, phase: 'idle' });

  // Listener de NUI (atualizações do client-script via SendNUIMessage)
  useEffect(() => {
    const handler = (e: MessageEvent) => {
      const { action, payload } = e.data || {};
      if (action === 'cfbr_guincho:estimate') setEstimate(payload as Estimate);
      if (action === 'cfbr_guincho:ride_update') setRide(payload as RideStatus);
    };
    window.addEventListener('message', handler);
    return () => window.removeEventListener('message', handler);
  }, []);

  const requestEstimate = () => fetchNui('cfbr_guincho:nui:requestEstimate');
  const confirmRide     = () => fetchNui('cfbr_guincho:nui:confirmRide');
  const cancelRide      = () => fetchNui('cfbr_guincho:nui:cancelRide', { rideId: ride.rideId });

  return (
    <section className="cfbr-section">
      <h2>📍 Solicitar Guincho</h2>

      <div className="cfbr-row">
        <span>Origem:</span>
        <strong>📍 Localização atual</strong>
      </div>
      <div className="cfbr-row">
        <span>Destino:</span>
        <button className="cfbr-btn-link" onClick={requestEstimate}>
          📍 Selecionar no mapa
        </button>
      </div>

      {estimate && (
        <div className="cfbr-card">
          <p>💰 Estimativa: <strong>R$ {estimate.price}</strong> ({estimate.distanceKm.toFixed(1)} km)</p>
          <p>🚛 Guincheiros online: <strong>{estimate.onlineDrivers}</strong></p>
        </div>
      )}

      {ride.phase === 'idle' && estimate && (
        <button className="cfbr-btn-primary" onClick={confirmRide}>
          SOLICITAR
        </button>
      )}

      {ride.phase !== 'idle' && (
        <div className="cfbr-card cfbr-status">
          {ride.phase === 'searching'   && <p>🔍 Procurando guincheiros...</p>}
          {ride.phase === 'on_the_way'  && <p>🚛 {ride.driverName} a caminho — ETA {ride.etaMin ?? '?'} min</p>}
          {ride.phase === 'in_route'    && <p>📦 Veículo em rota até o destino</p>}
          {ride.phase === 'completed'   && <p>✅ Entregue! Avalie no popup.</p>}
          {ride.phase === 'cancelled'   && <p>❌ Cancelado.</p>}
          {(ride.phase === 'searching' || ride.phase === 'on_the_way') && (
            <button className="cfbr-btn-secondary" onClick={cancelRide}>Cancelar (taxa)</button>
          )}
        </div>
      )}
    </section>
  );
};

export default ClientView;
