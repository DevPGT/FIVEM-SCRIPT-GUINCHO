/*
 * src/App.tsx — Componente raiz do app NPWD "Guincho C&F".
 * Decide qual perfil renderizar baseado no job do player.
 *
 * NOTA: O NPWD expõe `useNuiEvent`/`fetchNui` via @npwd/types — para manter
 * este projeto self-contained, declaramos um shim mínimo. Substitua pelos
 * imports reais (ex: `import { fetchNui } from '@common/utils/fetchNui'`) na
 * sua árvore NPWD.
 */

import React, { useEffect, useState } from 'react';
import ClientView from './ClientView';
import GuincheiroView from './GuincheiroView';
import './styles.css';

// ─────── Shim NUI (substituir por util do NPWD na sua infra) ───────
declare const GetParentResourceName: () => string;
async function fetchNui<T = any>(event: string, data?: any): Promise<T> {
  const res = await fetch(`https://${GetParentResourceName()}/${event}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(data ?? {}),
  });
  return (await res.json()) as T;
}

interface PlayerInfo {
  isGuincheiro: boolean;
  status: 'offline' | 'online' | 'busy';
}

const App: React.FC = () => {
  const [info, setInfo] = useState<PlayerInfo | null>(null);

  useEffect(() => {
    // Pede ao client-script qual o perfil ativo
    fetchNui<PlayerInfo>('cfbr_guincho:nui:bootstrap')
      .then(setInfo)
      .catch(() => setInfo({ isGuincheiro: false, status: 'offline' }));
  }, []);

  if (!info) {
    return (
      <div className="cfbr-app cfbr-loading">
        <h1>🚛 Guincho C&F</h1>
        <p>Carregando...</p>
      </div>
    );
  }

  return (
    <div className="cfbr-app">
      <header className="cfbr-header">
        <h1>🚛 Guincho C&F</h1>
      </header>
      {info.isGuincheiro ? <GuincheiroView /> : <ClientView />}
    </div>
  );
};

export default App;
