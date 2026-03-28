import { useState } from 'react';
import type { Task } from '../lib/api';

function truncate(s: string, len = 10) {
  if (!s || s.length <= len * 2) return s || '—';
  return s.slice(0, len) + '…' + s.slice(-len);
}

function CopyButton({ text }: { text: string }) {
  const [copied, setCopied] = useState(false);
  const handleCopy = () => {
    navigator.clipboard.writeText(text);
    setCopied(true);
    setTimeout(() => setCopied(false), 2000);
  };
  return (
    <button
      onClick={handleCopy}
      className="ml-1.5 text-xs"
      style={{ color: copied ? 'var(--pass)' : 'var(--text-muted)', transition: 'all 150ms ease', transform: copied ? 'scale(1.15)' : 'scale(1)' }}
      title={copied ? 'Copied!' : 'Copy'}
    >
      {copied ? '✓' : 'copy'}
    </button>
  );
}

const EXPLORER = 'https://sepolia.basescan.org/tx/';

export default function DealReceipt({ task }: { task: Task }) {
  const passed = task.score !== undefined && task.score >= task.threshold;
  const scored = task.score !== undefined;
  const amountUsdc = (Number(task.amount) / 1e6).toFixed(2);

  return (
    <div className="rounded-xl p-5 space-y-4" style={{ background: 'var(--bg-surface)', border: '1px solid var(--border-subtle)' }}>
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <div className="text-xs uppercase tracking-wider" style={{ color: 'var(--text-muted)' }}>Deal Receipt</div>
          <div className="font-mono text-sm flex items-center" style={{ color: 'var(--text-secondary)' }}>
            {truncate(task.id)}
            <CopyButton text={task.id} />
          </div>
        </div>
        <StatusBadge status={task.status} />
      </div>

      {/* Description — truncated */}
      {task.description && (
        <p className="text-sm line-clamp-2" style={{ color: 'var(--text-secondary)' }}>
          {task.description}
        </p>
      )}

      {/* Flow — with accent arrows and slightly larger amount */}
      <div className="flex items-center gap-3 text-sm">
        <div className="font-mono" style={{ color: 'var(--text-muted)' }}>{truncate(task.depositor || '0x...', 6)}</div>
        <span className="text-lg font-bold" style={{ color: 'var(--accent)' }}>→</span>
        <div className="px-3 py-1 rounded text-sm font-semibold" style={{ background: 'var(--accent-bg)', border: '1px solid var(--accent-border)', color: 'var(--accent)' }}>
          {amountUsdc} USDC
        </div>
        <span className="text-lg font-bold" style={{ color: 'var(--accent)' }}>→</span>
        <div className="font-mono" style={{ color: 'var(--text-muted)' }}>{truncate(task.beneficiary || '0x...', 6)}</div>
      </div>

      {/* Score — prominent when present */}
      {scored && (
        <div className="space-y-2">
          <div className="flex items-center gap-3">
            <div className="text-sm" style={{ color: 'var(--text-muted)' }}>Score:</div>
            <div className="text-2xl font-bold" style={{ color: passed ? 'var(--pass)' : 'var(--fail)' }}>
              {task.score}/100
            </div>
            <div
              className="text-xs px-2 py-0.5 rounded-full font-medium"
              style={{
                background: passed ? 'var(--pass-bg)' : 'var(--fail-bg)',
                color: passed ? 'var(--pass)' : 'var(--fail)',
                border: `1px solid ${passed ? 'var(--pass-border)' : 'var(--fail-border)'}`,
              }}
            >
              {passed ? 'PASS' : 'FAIL'} (threshold: {task.threshold})
            </div>
          </div>
          {/* Score bar */}
          <div className="w-full h-1.5 rounded-full overflow-hidden" style={{ background: 'var(--bg-raised)' }}>
            <div
              className="h-full rounded-full transition-all"
              style={{
                width: `${task.score}%`,
                background: passed ? 'var(--pass)' : 'var(--fail)',
              }}
            />
          </div>
        </div>
      )}

      {/* Deadline */}
      <div className="text-sm" style={{ color: 'var(--text-muted)' }}>
        <span>Deadline: </span>
        <span style={{ color: 'var(--text-secondary)' }}>{new Date(task.deadline * 1000).toLocaleString()}</span>
      </div>

      {/* Tx hashes */}
      <div className="text-xs space-y-1">
        {task.txHash && (
          <div className="flex items-center gap-2">
            <span style={{ color: 'var(--text-muted)' }}>Create tx:</span>
            <a
              href={`${EXPLORER}${task.txHash}`}
              target="_blank"
              rel="noopener"
              className="font-mono transition-colors hover:underline"
              style={{ color: 'var(--accent)' }}
            >
              {truncate(task.txHash, 8)}
            </a>
          </div>
        )}
      </div>
    </div>
  );
}

function StatusBadge({ status }: { status: string }) {
  const styles: Record<string, { bg: string; color: string; border: string }> = {
    pending: { bg: 'var(--warn-bg)', color: 'var(--warn)', border: 'var(--warn-border)' },
    active: { bg: 'var(--accent-bg)', color: 'var(--accent)', border: 'var(--accent-border)' },
    scored: { bg: 'var(--pass-bg)', color: 'var(--pass)', border: 'var(--pass-border)' },
    refunded: { bg: 'var(--fail-bg)', color: 'var(--fail)', border: 'var(--fail-border)' },
  };
  const s = styles[status] || { bg: 'var(--bg-raised)', color: 'var(--text-muted)', border: 'var(--border-subtle)' };
  return (
    <span
      className={`text-xs px-2 py-0.5 rounded-full font-medium${status === 'active' ? ' badge-active' : ''}`}
      style={{ background: s.bg, color: s.color, border: `1px solid ${s.border}` }}
    >
      {status.toUpperCase()}
    </span>
  );
}
