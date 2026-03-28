import type { Tab } from '../App';

const tabs: { key: Tab; label: string }[] = [
  { key: 'landing', label: 'Home' },
  { key: 'protocol', label: 'Protocol' },
  { key: 'marketplace', label: 'Marketplace' },
];

export default function Layout({
  tab,
  setTab,
  children,
}: {
  tab: Tab;
  setTab: (t: Tab) => void;
  children: React.ReactNode;
}) {
  return (
    <div className="min-h-screen flex flex-col" style={{ background: 'var(--bg-deep)' }}>
      <nav className="sticky top-0 z-50" style={{ borderBottom: '1px solid var(--border-subtle)', background: 'rgba(12, 13, 14, 0.92)', backdropFilter: 'blur(12px)' }}>
        <div className="max-w-5xl mx-auto px-6 flex items-center justify-between h-14">
          <button
            onClick={() => setTab('landing')}
            className="text-base font-semibold tracking-tight transition-colors"
            style={{ color: 'var(--text-primary)' }}
          >
            ThresholdGatedDrain
          </button>
          <div className="flex gap-1">
            {tabs.map((t) => (
              <button
                key={t.key}
                onClick={() => setTab(t.key)}
                className="px-3 py-1.5 rounded-md text-sm font-medium transition-colors relative"
                style={{
                  background: tab === t.key ? 'var(--accent-bg)' : 'transparent',
                  color: tab === t.key ? 'var(--accent)' : 'var(--text-muted)',
                  borderBottom: tab === t.key ? '2px solid var(--accent)' : '2px solid transparent',
                }}
              >
                {t.label}
              </button>
            ))}
          </div>
        </div>
      </nav>
      <main className="flex-1 tab-content" key={tab}>{children}</main>
    </div>
  );
}
