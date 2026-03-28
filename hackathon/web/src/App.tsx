import { useState } from 'react';
import Layout from './components/Layout';
import Landing from './components/Landing';
import Protocol from './components/Protocol';
import Marketplace from './components/Marketplace';
import ErrorBoundary from './components/ErrorBoundary';

export type Tab = 'landing' | 'protocol' | 'marketplace';

export default function App() {
  const [tab, setTab] = useState<Tab>('landing');

  return (
    <ErrorBoundary>
      <Layout tab={tab} setTab={setTab}>
        {tab === 'landing' && <Landing setTab={setTab} />}
        {tab === 'protocol' && <Protocol />}
        {tab === 'marketplace' && <Marketplace />}
      </Layout>
    </ErrorBoundary>
  );
}
