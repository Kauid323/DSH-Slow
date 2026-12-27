// Manual editing of the *next request's* projected context. Original session
// events stay intact; edits append official surface replacements, like the
// upstream compaction projector. Only plain user text is offered initially.
import { randomUUID } from 'node:crypto';

export const contextEditorPath = '/dsh-go/v1/context-editor';
const OMIT = 'dsh-go-context/omitted';
const MAX_TEXT = 512 * 1024;

const fail = (message, status = 400, code = 'context-edit-failed') =>
  Object.assign(new Error(message), { status, contextCode: code });
const original = e => e?.type === 'user/message' ? e.data : e?.data?.message;
const textOf = m => m?.content?.filter(b => b.type === 'text').map(b => b.text).join('') ?? '';
const visible = m => m.content.map(b => b.type === 'text' ? b.text : b.type === 'image' ? '[图片]' : b.type === 'file' ? '[文件]' : '').filter(Boolean).join('\n');
const editable = m => m?.role === 'user' && ['user', 'compact-checkpoint', 'dsh-go-context/summary'].includes(m.source?.kind)
  && m.content.some(b => b.type === 'text') && textOf(m).length <= MAX_TEXT;

export function createContextEditorRoutes(ctx, { send, readBody }) {
  async function agentOf(sessionId) {
    const agents = ctx.get('agents');
    const agent = agents?.get?.(sessionId);
    if (!agent?.session || agent.session.id !== sessionId) throw fail('请先打开该会话，再编辑上下文。', 409, 'context/not-open');
    if (typeof agent.runMaintenance !== 'function' || typeof agent.session.readEvents !== 'function') {
      throw fail('当前 DSH 版本不支持编辑上下文，请升级引擎。', 409, 'context/unsupported');
    }
    return agent;
  }
  async function snapshot(sessionId) {
    const agent = await agentOf(sessionId);
    const session = agent.session;
    const events = await session.readEvents();
    const rows = [];
    for (const [index, seq] of session.surface.nodes.entries()) {
      const event = events[seq];
      const message = session.deriveEventMessage?.(event) ?? original(event);
      if (!message?.content) continue;
      rows.push({ seq, index, role: message.role ?? 'unknown', editable: editable(message),
        text: visible(message).slice(0, 6000), length: textOf(message).length,
        source: message.source?.kind ?? '' });
    }
    return { revision: session.seq, rows };
  }
  async function apply(input) {
    if (!Number.isSafeInteger(input.revision) || input.revision < 0) throw fail('invalid revision');
    const agent = await agentOf(input.sessionId);
    const session = agent.session;
    return agent.runMaintenance(async cancelled => {
      const events = await session.readEvents();
      if (session.seq !== input.revision || events.length !== session.seq) throw fail('上下文已变化，请刷新后重试。', 409, 'context/changed');
      if (!session.surface.nodes.includes(input.seq)) throw fail('这条内容已不在上下文中。', 409, 'context/changed');
      const current = session.deriveEventMessage(events[input.seq]) ?? original(events[input.seq]);
      if (!editable(current)) throw fail('当前仅支持编辑用户文字消息。');
      let next;
      if (input.action === 'exclude') {
        next = { id: randomUUID(), role: 'user', source: { kind: OMIT }, content: [{ type: 'text', text: '[已省略]' }] };
      } else {
        if (typeof input.text !== 'string' || !input.text.trim() || input.text.length > MAX_TEXT) throw fail('内容不能为空，或超过长度限制。');
        const content = [];
        let used = false;
        for (const block of current.content) {
          if (block.type === 'text') { if (!used) content.push({ type: 'text', text: input.text }); used = true; }
          else content.push(block);
        }
        next = { ...current, id: randomUUID(), source: current.source?.kind === 'compact-checkpoint' ? { kind: 'dsh-go-context/summary' } : current.source, content };
      }
      cancelled?.throwIfAborted?.();
      const batch = events.length;
      session.append([
        ['compaction/prune', {
          shadowedRange: { start: input.seq, end: input.seq }, shadowedSeqs: [input.seq], shadowedTokenCount: 0,
          contextEditor: { v: 1, batch, action: input.action === 'exclude' ? 'exclude' : 'edit' },
        }],
        ['user/message', next, { surfaceOp: { op: 'replace', startSeq: input.seq, endSeq: input.seq }, sourceEventSeqs: [batch, input.seq] }],
      ]);
      const sessions = ctx.get('sessions');
      if (sessions?.flush) await sessions.flush(session);
      return { revision: session.seq };
    });
  }
  return {
    async handle(req, res, path) {
      if (path !== contextEditorPath) return false;
      if (req.method !== 'POST') { send(res, 405); return true; }
      try {
        const input = JSON.parse((await readBody(req, 1024 * 1024)).toString('utf8'));
        if (typeof input.sessionId !== 'string' || !input.sessionId || input.sessionId.length > 512) throw fail('invalid session');
        if (input.action === 'snapshot') send(res, 200, await snapshot(input.sessionId));
        else if (input.action === 'edit' || input.action === 'exclude') send(res, 200, await apply(input));
        else throw fail('unknown operation');
      } catch (err) {
        send(res, err.status ?? 500, { error: { code: err.contextCode ?? 'context-edit-failed', message: String(err.message ?? err) } });
      }
      return true;
    },
  };
}
