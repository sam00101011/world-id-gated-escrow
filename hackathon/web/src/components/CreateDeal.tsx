import { useState, useEffect } from 'react';
import { createTask } from '../lib/api';
import ArbiterPicker from './ArbiterPicker';

function isValidAddress(addr: string): boolean {
  return /^0x[a-fA-F0-9]{40}$/.test(addr);
}

const DEADLINES = [
  { label: '1 hour', value: '1h' },
  { label: '6 hours', value: '6h' },
  { label: '24 hours', value: '24h' },
  { label: '7 days', value: '7d' },
];

const deadlineMap: Record<string, number> = {
  '1h': 3600, '6h': 21600, '24h': 86400, '7d': 604800,
};

export default function CreateDeal({ onCreated }: { onCreated: () => void }) {
  const [description, setDescription] = useState('');
  const [beneficiary, setBeneficiary] = useState('');
  const [arbiter, setArbiter] = useState('');
  const [amount, setAmount] = useState('1');
  const [threshold, setThreshold] = useState(70);
  const [deadline, setDeadline] = useState('24h');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [successData, setSuccessData] = useState<{ message: string; txHash?: string } | null>(null);
  const [beneficiaryError, setBeneficiaryError] = useState('');
  const [arbiterError, setArbiterError] = useState('');

  // Auto-clear success message after 5 seconds
  useEffect(() => {
    if (successData) {
      const timer = setTimeout(() => setSuccessData(null), 5000);
      return () => clearTimeout(timer);
    }
  }, [successData]);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();

    // Validate addresses before submission
    let hasError = false;
    if (beneficiary && !isValidAddress(beneficiary)) {
      setBeneficiaryError('Invalid address — must be 0x followed by 40 hex characters');
      hasError = true;
    }
    if (arbiter && !isValidAddress(arbiter)) {
      setArbiterError('Invalid address — must be 0x followed by 40 hex characters');
      hasError = true;
    }
    if (hasError) return;

    setLoading(true);
    setError('');
    setSuccessData(null);

    const amountRaw = String(Math.floor(parseFloat(amount) * 1e6));
    const deadlineTs = Math.floor(Date.now() / 1000) + (deadlineMap[deadline] || 86400);

    const result = await createTask({
      description,
      beneficiary,
      arbiter,
      amount: amountRaw,
      threshold,
      deadline: deadlineTs,
    });
    setLoading(false);
    if (result.success) {
      setSuccessData({
        message: 'Deal created!',
        txHash: (result as any).txHash,
      });
      setDescription('');
      setBeneficiary('');
      setArbiter('');
      setAmount('1');
      setThreshold(70);
      setBeneficiaryError('');
      setArbiterError('');
      onCreated();
    } else {
      setError(result.error || 'Failed to create deal');
    }
  };

  return (
    <div className="rounded-xl p-5" style={{ background: 'var(--bg-surface)', border: '1px solid var(--border-subtle)' }}>
      <h3 className="text-lg font-semibold mb-4" style={{ color: 'var(--text-primary)' }}>Create Deal</h3>
      <form onSubmit={handleSubmit} className="space-y-5">
        <div>
          <label className="block text-sm mb-1" style={{ color: 'var(--text-secondary)' }}>Description</label>
          <input
            type="text"
            value={description}
            onChange={(e) => setDescription(e.target.value)}
            placeholder="Review my smart contract for vulnerabilities"
            className="w-full rounded-lg px-3 py-2 text-sm transition-colors"
            style={{ background: 'var(--bg-raised)', border: '1px solid var(--border-subtle)', color: 'var(--text-primary)' }}
            required
          />
        </div>
        <div>
          <label className="block text-sm mb-1" style={{ color: 'var(--text-secondary)' }}>Beneficiary Address</label>
          <input
            type="text"
            value={beneficiary}
            onChange={(e) => setBeneficiary(e.target.value)}
            onBlur={() => {
              if (beneficiary && !isValidAddress(beneficiary)) {
                setBeneficiaryError('Invalid address — must be 0x followed by 40 hex characters');
              } else {
                setBeneficiaryError('');
              }
            }}
            placeholder="0x..."
            className="w-full rounded-lg px-3 py-2 text-sm font-mono transition-colors"
            style={{ background: 'var(--bg-raised)', border: '1px solid var(--border-subtle)', color: 'var(--text-primary)' }}
            required
          />
          {beneficiaryError && (
            <p className="text-xs mt-1" style={{ color: 'var(--fail)' }}>{beneficiaryError}</p>
          )}
        </div>
        <ArbiterPicker
          value={arbiter}
          onChange={setArbiter}
          onBlur={() => {
            if (arbiter && !isValidAddress(arbiter)) {
              setArbiterError('Invalid address — must be 0x followed by 40 hex characters');
            } else {
              setArbiterError('');
            }
          }}
          error={arbiterError}
        />
        <div className="grid grid-cols-2 gap-4">
          <div>
            <label className="block text-sm mb-1" style={{ color: 'var(--text-secondary)' }}>Amount (USDC)</label>
            <input
              type="number"
              value={amount}
              onChange={(e) => setAmount(e.target.value)}
              min="0.01"
              step="0.01"
              className="w-full rounded-lg px-3 py-2 text-sm transition-colors"
              style={{ background: 'var(--bg-raised)', border: '1px solid var(--border-subtle)', color: 'var(--text-primary)' }}
              required
            />
            <p className="text-xs mt-1" style={{ color: 'var(--text-muted)' }}>Locked in escrow until scored or deadline passes</p>
          </div>
          <div>
            <label className="block text-sm mb-1" style={{ color: 'var(--text-secondary)' }}>Deadline</label>
            <select
              value={deadline}
              onChange={(e) => setDeadline(e.target.value)}
              aria-label="Deadline duration"
              className="w-full rounded-lg px-3 py-2 text-sm transition-colors"
              style={{ background: 'var(--bg-raised)', border: '1px solid var(--border-subtle)', color: 'var(--text-primary)' }}
            >
              {DEADLINES.map((d) => (
                <option key={d.value} value={d.value}>
                  {d.label}
                </option>
              ))}
            </select>
            <p className="text-xs mt-1" style={{ color: 'var(--text-muted)' }}>After this time, the depositor can reclaim funds if unscored</p>
          </div>
        </div>
        <div>
          <label className="block text-sm mb-1" style={{ color: 'var(--text-secondary)' }}>
            Quality Threshold: <span className="font-semibold" style={{ color: 'var(--accent)' }}>{threshold}</span>/100
          </label>
          <input
            type="range"
            min="1"
            max="100"
            value={threshold}
            onChange={(e) => setThreshold(Number(e.target.value))}
            aria-label="Quality threshold"
            className="w-full"
            style={{ accentColor: 'var(--accent)' }}
          />
          <div className="flex justify-between text-xs" style={{ color: 'var(--text-muted)' }}>
            <span>Lenient</span>
            <span>Strict</span>
          </div>
          <p className="text-xs mt-1" style={{ color: 'var(--text-muted)' }}>Minimum score required to release payment to the beneficiary</p>
        </div>
        {error && <div className="text-sm rounded-lg px-3 py-2" style={{ color: 'var(--fail)', background: 'var(--fail-bg)', border: '1px solid var(--fail-border)' }}>{error}</div>}
        {successData && (
          <div className="text-sm rounded-lg px-3 py-2" style={{ color: 'var(--pass)', background: 'var(--pass-bg)', border: '1px solid var(--pass-border)' }}>
            <div>{successData.message}</div>
            {successData.txHash && (
              <a
                href={`https://sepolia.basescan.org/tx/${successData.txHash}`}
                target="_blank"
                rel="noopener"
                className="text-xs font-mono underline mt-1 block"
                style={{ color: 'var(--pass)' }}
              >
                View on Explorer →
              </a>
            )}
          </div>
        )}
        <button
          type="submit"
          disabled={loading}
          className="w-full py-2.5 disabled:opacity-50 font-medium rounded-lg transition-all hover:brightness-110 hover:scale-[1.01] active:scale-[0.99]"
          style={{ background: 'var(--accent)', color: 'var(--bg-deep)' }}
        >
          {loading ? 'Creating...' : 'Create Deal'}
        </button>
      </form>
    </div>
  );
}
