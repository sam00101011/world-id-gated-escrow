const API_BASE = import.meta.env.VITE_API_URL || 'http://localhost:4021';

export interface Task {
  id: string;
  description: string;
  depositor: string;
  beneficiary: string;
  arbiter: string;
  amount: string;           // string because bigint gets serialized as string
  threshold: number;
  deadline: number;         // unix timestamp (number, not string)
  status: 'pending' | 'active' | 'scored' | 'refunded';
  score?: number;
  txHash?: string;
  category?: string;
}

export interface CreateTaskParams {
  description: string;
  beneficiary: string;
  arbiter: string;           // REQUIRED by backend
  amount: string;            // raw token units (e.g. "1000000" for 1 USDC)
  threshold: number;
  deadline: number;          // unix timestamp
}

export interface ScoreTaskParams {
  taskId: string;
  score: number;
  arbiterAddress: string;    // not 'arbiter'
}

export async function getTasks(): Promise<Task[]> {
  try {
    const res = await fetch(`${API_BASE}/tasks`);
    if (!res.ok) throw new Error('Failed to fetch tasks');
    const data = await res.json();
    return data.tasks || data || [];
  } catch (e) {
    console.error('getTasks error:', e);
    return [];
  }
}

export async function createTask(params: CreateTaskParams): Promise<{ success: boolean; task?: Task; error?: string }> {
  try {
    const res = await fetch(`${API_BASE}/task`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(params),
    });
    const data = await res.json();
    return { success: res.ok, ...data };
  } catch (e: any) {
    return { success: false, error: e.message };
  }
}

export async function scoreTask(params: ScoreTaskParams): Promise<{ success: boolean; error?: string }> {
  try {
    const res = await fetch(`${API_BASE}/score`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(params),
    });
    const data = await res.json();
    return { success: res.ok, ...data };
  } catch (e: any) {
    return { success: false, error: e.message };
  }
}

export async function getSuggestedArbiters(): Promise<any[]> {
  try {
    const res = await fetch(`${API_BASE}/arbiters/suggested`);
    if (!res.ok) return [];
    return (await res.json()).arbiters || [];
  } catch {
    return [];
  }
}

export async function getWorldIdConfig(): Promise<any> {
  try {
    const res = await fetch(`${API_BASE}/world-id/config`);
    return await res.json();
  } catch {
    return null;
  }
}
