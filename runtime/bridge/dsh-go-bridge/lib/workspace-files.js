// Explicit workspace mutations for the app's file browser. Official
// workspaceFiles is read-only, so this bridge owns the narrow write surface:
// create an empty file/folder and delete a regular file. It never accepts a
// host path from the client; the Session's own workspace root is the fence.
import { lstat, mkdir, realpath, unlink, writeFile } from 'node:fs/promises';
import { join, relative, resolve, sep } from 'node:path';

export const workspaceFilesEditPath = '/dsh-go/v1/workspace-files/edit';

function fail(message, code = 'workspace-file-invalid') {
  return Object.assign(new Error(message), { workspaceCode: code });
}

function relativeInside(root, target) {
  const rel = relative(root, target);
  if (!rel || rel === '..' || rel.startsWith(`..${sep}`) || rel.startsWith(sep)) {
    throw fail('outside workspace', 'workspace-file/outside-workspace');
  }
  return rel.split(sep).join('/');
}

function validName(value) {
  return typeof value === 'string' && value.length > 0 && value.length <= 255
    && value !== '.' && value !== '..' && !/[/\\\0]/.test(value);
}

function pathParts(value) {
  if (typeof value !== 'string' || value.length > 4096 || value.includes('\0') || value.includes('\\')) throw fail('invalid path');
  if (value.split('/').some(part => part === '..' || part === '.')) throw fail('invalid path');
  return value.split('/').filter(Boolean);
}

export function createWorkspaceFilesRoutes(ctx, { send, readBody }) {
  const error = (res, status, err) => send(res, status, {
    error: { code: err?.workspaceCode ?? 'workspace-file-failed', message: String(err?.message ?? 'workspace file operation failed') },
  });
  return {
    async handle(req, res, path) {
      if (path !== workspaceFilesEditPath) return false;
      if (req.method !== 'POST') { send(res, 405); return true; }
      try {
        const input = JSON.parse((await readBody(req, 8192)).toString('utf8'));
        const { sessionId, op } = input;
        if (typeof sessionId !== 'string' || !sessionId || !['create-file', 'create-folder', 'delete'].includes(op)) throw fail('invalid operation');
        const files = ctx.get('workspaceFiles');
        const scope = await files?.scopeOf(sessionId, AbortSignal.timeout(5000));
        if (!scope?.workspaceRoot) { error(res, 404, fail('workspace not found', 'workspace-file/not-found')); return true; }
        const root = await realpath(scope.workspaceRoot);
        const parts = pathParts(input.parent ?? '');
        if (op === 'delete') {
          if (typeof input.path !== 'string') throw fail('file path required');
          parts.push(...pathParts(input.path));
          if (parts.length === 0) throw fail('file path required');
        } else {
          if (!validName(input.name)) throw fail('invalid name');
          parts.push(input.name);
        }
        const realParent = await realpath(resolve(root, ...parts.slice(0, -1)));
        const relDir = relative(root, realParent);
        if (relDir === '..' || relDir.startsWith(`..${sep}`) || relDir.startsWith(sep)) throw fail('outside workspace', 'workspace-file/outside-workspace');
        const target = join(realParent, parts.at(-1));
        const rel = relativeInside(root, target);
        if (op === 'delete') {
          const info = await lstat(target);
          if (!info.isFile() || info.isSymbolicLink()) throw fail('only regular files can be deleted', 'workspace-file/not-file');
          await unlink(target);
        } else if (op === 'create-folder') {
          await mkdir(target);
        } else {
          await writeFile(target, '', { flag: 'wx' });
        }
        send(res, 200, { ok: true, path: rel, operation: op });
      } catch (err) {
        const code = err?.code === 'EEXIST' ? 409 : err?.code === 'ENOENT' ? 404 : err?.workspaceCode ? 400 : 500;
        if (code === 500) ctx.logger?.warn?.(err);
        error(res, code, err);
      }
      return true;
    },
  };
}
