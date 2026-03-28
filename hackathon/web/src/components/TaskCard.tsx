import type { Task } from '../lib/api';

function timeLeft(deadline: number): string {
  const now = Math.floor(Date.now() / 1000);
  const diff = deadline - now;
  if (diff <= 0) return 'Expired';
  const hours = Math.floor(diff / 3600);
  if (hours >= 24) return `${Math.floor(hours / 24)}d ${hours % 24}h`;
  const mins = Math.floor((diff % 3600) / 60);
  return `${hours}h ${mins}m`;
}

const statusStyles: Record<string, { bg: string; color: string; border: string }> = {
  pending: { bg: 'var(--warn-bg)', color: 'var(--warn)', border: 'var(--warn-border)' },
  active: { bg: 'var(--accent-bg)', color: 'var(--accent)', border: 'var(--accent-border)' },
  scored: { bg: 'var(--pass-bg)', color: 'var(--pass)', border: 'var(--pass-border)' },
  refunded: { bg: 'var(--fail-bg)', color: 'var(--fail)', border: 'var(--fail-border)' },
};

export default function TaskCard({
  task,
  onClick,
}: {
  task: Task;
  onClick: () => void;
}) {
  const s = statusStyles[task.status] || { bg: 'var(--bg-raised)', color: 'var(--text-muted)', border: 'var(--border-subtle)' };
  return (
    <button
      onClick={onClick}
      className="task-card w-full text-left rounded-xl p-5 group"
      style={{ background: 'var(--bg-surface)', border: '1px solid var(--border-subtle)' }}
    >
      <div className="flex items-start justify-between mb-3">
        <div className="flex-1 mr-3">
          <p className="text-sm font-medium transition-colors line-clamp-2" style={{ color: 'var(--text-primary)' }}>
            {task.description}
          </p>
        </div>
        <span
          className={`text-xs px-2 py-0.5 rounded-full font-medium${task.status === 'active' ? ' badge-active' : ''}`}
          style={{ background: s.bg, color: s.color, border: `1px solid ${s.border}` }}
        >
          {task.status.toUpperCase()}
        </span>
      </div>
      <div className="flex items-center gap-4 text-xs" style={{ color: 'var(--text-muted)' }}>
        <span className="font-semibold" style={{ color: 'var(--accent)' }}>{(Number(task.amount) / 1e6).toFixed(2)} USDC</span>
        <span>Threshold: {task.threshold}/100</span>
        <span>{timeLeft(task.deadline)}</span>
        {task.category && (
          <span className="px-2 py-0.5 rounded-md" style={{ background: 'var(--bg-raised)', color: 'var(--text-muted)' }}>{task.category}</span>
        )}
      </div>
    </button>
  );
}
