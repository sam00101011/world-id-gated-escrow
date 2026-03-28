import type { Tab } from '../App';

const CONTRACT = '0xd17A456971ad47ab3d1B54168d25296f693c11a5';
const EXPLORER = `https://sepolia.basescan.org/address/${CONTRACT}`;
const GITHUB = 'https://github.com/sam00101011/contracts-autofoundry';

export default function Landing({ setTab }: { setTab: (t: Tab) => void }) {
  return (
    <div className="max-w-3xl mx-auto px-6 py-20">
      {/* Hero — no gradient, no emoji, just the idea */}
      <div className="animate-in" style={{ animationDelay: '0.1s', marginBottom: '6rem' }}>
        <p
          className="font-mono uppercase mb-4"
          style={{ color: 'var(--accent)', fontSize: 'var(--text-xs)', letterSpacing: '0.15em' }}
        >
          Settlement Primitive
        </p>
        <h1
          className="font-bold tracking-tight mb-6"
          style={{ color: 'var(--text-primary)', fontSize: 'var(--text-4xl)', lineHeight: 'var(--leading-tight)' }}
        >
          Quality-gated escrow<br />for the agent economy
        </h1>
        <p
          className="max-w-xl"
          style={{ color: 'var(--text-secondary)', fontSize: 'var(--text-lg)', lineHeight: 'var(--leading-relaxed)' }}
        >
          An arbiter scores the work. If the score passes the threshold,
          payment releases. If not, the client gets refunded. Three paths,
          no ambiguity.
        </p>
      </div>

      {/* Settlement Truth Table */}
      <div className="animate-in" style={{ animationDelay: '0.2s', marginBottom: '6rem' }}>
        <h2
          className="font-mono uppercase mb-6"
          style={{ color: 'var(--text-muted)', fontSize: 'var(--text-xs)', letterSpacing: '0.15em' }}
        >
          Settlement Logic
        </h2>
        <div className="space-y-2">
          <div className="animate-in flex items-center justify-between py-3 px-4 rounded-lg" style={{ animationDelay: '0.25s', background: 'var(--pass-bg)', border: '1px solid var(--pass-border)' }}>
            <code className="text-sm font-mono" style={{ color: 'var(--pass)' }}>score ≥ threshold</code>
            <span className="text-sm font-medium" style={{ color: 'var(--pass)' }}>Beneficiary paid</span>
          </div>
          <div className="animate-in flex items-center justify-between py-3 px-4 rounded-lg" style={{ animationDelay: '0.3s', background: 'var(--fail-bg)', border: '1px solid var(--fail-border)' }}>
            <code className="text-sm font-mono" style={{ color: 'var(--fail)' }}>score &lt; threshold</code>
            <span className="text-sm font-medium" style={{ color: 'var(--fail)' }}>Depositor refunded</span>
          </div>
          <div className="animate-in flex items-center justify-between py-3 px-4 rounded-lg" style={{ animationDelay: '0.35s', background: 'var(--warn-bg)', border: '1px solid var(--warn-border)' }}>
            <code className="text-sm font-mono" style={{ color: 'var(--warn)' }}>no score by deadline</code>
            <span className="text-sm font-medium" style={{ color: 'var(--warn)' }}>Depositor refunds</span>
          </div>
        </div>
      </div>

      {/* Roles — no emoji, no cards-on-cards, just a clean flow */}
      <div className="animate-in" style={{ animationDelay: '0.4s', marginBottom: '6rem' }}>
        <h2
          className="font-mono uppercase mb-6"
          style={{ color: 'var(--text-muted)', fontSize: 'var(--text-xs)', letterSpacing: '0.15em' }}
        >
          Three Roles
        </h2>
        <div className="flex flex-col sm:flex-row items-stretch sm:items-center gap-3 sm:gap-2">
          {[
            { role: 'Client', sub: 'Deposits payment' },
            { role: 'Arbiter', sub: 'Scores the work' },
            { role: 'Beneficiary', sub: 'Receives payment' },
          ].map((r, i) => (
            <div key={r.role} className="flex items-center gap-2 flex-1">
              {i > 0 && <span className="hidden sm:block text-lg" style={{ color: 'var(--border-default)' }}>→</span>}
              <div className="flex-1 py-3 px-4 rounded-lg" style={{ background: 'var(--bg-raised)', border: '1px solid var(--border-subtle)' }}>
                <div className="text-sm font-semibold" style={{ color: 'var(--text-primary)' }}>{r.role}</div>
                <div className="text-xs" style={{ color: 'var(--text-muted)' }}>{r.sub}</div>
              </div>
            </div>
          ))}
        </div>
      </div>

      {/* Integrations — text only, no emoji badges */}
      <div className="animate-in" style={{ animationDelay: '0.5s', marginBottom: '6rem' }}>
        <h2
          className="font-mono uppercase mb-6"
          style={{ color: 'var(--text-muted)', fontSize: 'var(--text-xs)', letterSpacing: '0.15em' }}
        >
          Built With
        </h2>
        <div className="flex flex-wrap gap-3">
          {[
            { name: 'World ID', desc: 'Human verification for arbiters' },
            { name: 'x402', desc: 'HTTP micropayment protocol' },
            { name: 'XMTP', desc: 'Agent messaging layer' },
            { name: 'Base', desc: 'USDC settlement chain' },
          ].map((tech) => (
            <div
              key={tech.name}
              className="py-2 px-3 rounded-lg text-sm"
              style={{ background: 'var(--bg-raised)', border: '1px solid var(--border-subtle)' }}
            >
              <span className="font-medium" style={{ color: 'var(--text-primary)' }}>{tech.name}</span>
              <span className="mx-1.5" style={{ color: 'var(--border-default)' }}>·</span>
              <span style={{ color: 'var(--text-muted)' }}>{tech.desc}</span>
            </div>
          ))}
        </div>
      </div>

      {/* CTAs */}
      <div className="animate-in flex flex-wrap gap-3" style={{ animationDelay: '0.6s', marginBottom: '6rem' }}>
        <button
          onClick={() => setTab('protocol')}
          className="px-5 py-2.5 rounded-lg text-sm font-medium transition-all hover:brightness-110 hover:scale-[1.01] active:scale-[0.99]"
          style={{ background: 'var(--accent)', color: 'var(--bg-deep)' }}
        >
          Open Protocol →
        </button>
        <button
          onClick={() => setTab('marketplace')}
          className="px-5 py-2.5 rounded-lg text-sm font-medium transition-all hover:brightness-110 hover:scale-[1.01] active:scale-[0.99]"
          style={{ background: 'var(--bg-raised)', color: 'var(--text-secondary)', border: '1px solid var(--border-subtle)' }}
        >
          Browse Tasks
        </button>
      </div>

      {/* Footer — minimal, left-aligned */}
      <footer className="animate-in pt-8 text-sm space-y-3 text-left" style={{ animationDelay: '0.7s', borderTop: '1px solid var(--border-subtle)', color: 'var(--text-muted)' }}>
        <div>
          <span className="font-mono text-xs" style={{ color: 'var(--text-secondary)' }}>{CONTRACT}</span>
        </div>
        <div className="flex gap-4">
          <a href={GITHUB} target="_blank" rel="noopener" className="hover:underline" style={{ color: 'var(--text-secondary)' }}>GitHub</a>
          <a href={EXPLORER} target="_blank" rel="noopener" className="hover:underline" style={{ color: 'var(--text-secondary)' }}>Explorer</a>
        </div>
      </footer>
    </div>
  );
}
