import { useState } from 'react';
import { scoreTask } from '../lib/api';
import type { Task } from '../lib/api';

function isValidAddress(addr: string): boolean {
  return /^0x[a-fA-F0-9]{40}$/.test(addr);
}

export default function ScoreDeal({
  tasks,
  onScored,
}: {
  tasks: Task[];
  onScored: () => void;
}) {
  const [taskId, setTaskId] = useState('');
  const [score, setScore] = useState(75);
  const [arbiter, setArbiter] = useState('');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [successData, setSuccessData] = useState<{ message: string; txHash?: string } | null>(null);
  const [arbiterError, setArbiterError] = useState('');

  const activeTasks = tasks.filter((t) => t.status === 'active');

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();

    // Validate address before submission
    if (arbiter && !isValidAddress(arbiter)) {
      setArbiterError('Invalid address — must be 0x followed by 40 hex characters');
      return;
    }

    setLoading(true);
    setError('');
    setSuccessData(null);
    const result = await scoreTask({ taskId, score, arbiterAddress: arbiter });
    setLoading(false);
    if (result.success) {
      const passed = score >= (tasks.find((t) => t.id === taskId)?.threshold || 70);
      setSuccessData({
        message: `Scored! ${passed ? '✓ PASS' : '✗ FAIL'}`,
        txHash: (result as any).txHash,
      });
      setArbiterError('');
      onScored();
    } else {
      setError(result.error || 'Failed to score');
    }
  };

  const selectedThreshold = tasks.find(t => t.id === taskId)?.threshold;

  return (
    <div className="rounded-xl p-5" style={{ background: 'var(--bg-surface)', border: '1px solid var(--border-subtle)' }}>
      <h3 className="text-lg font-semibold mb-4" style={{ color: 'var(--text-primary)' }}>Score Deal</h3>
      <form onSubmit={handleSubmit} className="space-y-5">
        <div>
          <label className="block text-sm mb-1" style={{ color: 'var(--text-secondary)' }}>Deal ID</label>
          {activeTasks.length > 0 ? (
            <select
              value={taskId}
              onChange={(e) => setTaskId(e.target.value)}
              aria-label="Select a deal to score"
              className="w-full rounded-lg px-3 py-2 text-sm font-mono transition-colors"
              style={{ background: 'var(--bg-raised)', border: '1px solid var(--border-subtle)', color: 'var(--text-primary)' }}
              required
            >
              <option value="">Select a deal...</option>
              {activeTasks.map((t) => (
                <option key={t.id} value={t.id}>
                  {t.id.slice(0, 10)}… — {t.description.slice(0, 30)}
                </option>
              ))}
            </select>
          ) : (
            <input
              type="text"
              value={taskId}
              onChange={(e) => setTaskId(e.target.value)}
              placeholder="Deal ID"
              className="w-full rounded-lg px-3 py-2 text-sm font-mono transition-colors"
              style={{ background: 'var(--bg-raised)', border: '1px solid var(--border-subtle)', color: 'var(--text-primary)' }}
              required
            />
          )}
        </div>
        <div>
          <label className="block text-sm mb-1" style={{ color: 'var(--text-secondary)' }}>Arbiter Address</label>
          <input
            type="text"
            value={arbiter}
            onChange={(e) => setArbiter(e.target.value)}
            onBlur={() => {
              if (arbiter && !isValidAddress(arbiter)) {
                setArbiterError('Invalid address — must be 0x followed by 40 hex characters');
              } else {
                setArbiterError('');
              }
            }}
            placeholder="0x..."
            className="w-full rounded-lg px-3 py-2 text-sm font-mono transition-colors"
            style={{ background: 'var(--bg-raised)', border: '1px solid var(--border-subtle)', color: 'var(--text-primary)' }}
            required
          />
          {arbiterError && (
            <p className="text-xs mt-1" style={{ color: 'var(--fail)' }}>{arbiterError}</p>
          )}
        </div>
        <div>
          <label className="block text-sm mb-1" style={{ color: 'var(--text-secondary)' }}>
            Score: <span className="font-semibold" style={{ color: score >= (tasks.find(t => t.id === taskId)?.threshold || 70) ? 'var(--pass)' : 'var(--fail)' }}>{score}</span>/100
            {taskId && (
              <span className="ml-2 text-xs" style={{ color: 'var(--text-muted)' }}>
                threshold: {tasks.find(t => t.id === taskId)?.threshold || '—'}
              </span>
            )}
          </label>
          <input
            type="range"
            min="0"
            max="100"
            value={score}
            onChange={(e) => setScore(Number(e.target.value))}
            aria-label="Score value"
            className="w-full"
            style={{ accentColor: 'var(--accent)' }}
          />
          {/* Threshold marker on slider */}
          {taskId && selectedThreshold !== undefined && (
            <div className="relative h-1">
              <div
                className="absolute top-0 w-0.5 h-3 -mt-1"
                style={{ left: `${selectedThreshold}%`, background: 'var(--text-muted)' }}
                title={`Threshold: ${selectedThreshold}`}
              />
            </div>
          )}
          <div className="flex justify-between text-xs" style={{ color: 'var(--text-muted)' }}>
            <span>0 — Reject</span>
            <span>100 — Perfect</span>
          </div>
          <p className="text-xs mt-1" style={{ color: 'var(--text-muted)' }}>
            {taskId
              ? `Score ≥ ${tasks.find(t => t.id === taskId)?.threshold || '?'} releases payment. Below refunds the depositor.`
              : 'Select a deal to see its threshold'}
          </p>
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
          style={{ background: 'var(--accent-dim)', color: 'var(--bg-deep)' }}
        >
          {loading ? 'Scoring...' : 'Submit Score'}
        </button>
      </form>
    </div>
  );
}
