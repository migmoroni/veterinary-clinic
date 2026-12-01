import { spawn } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';

const args = process.argv.slice(2);
if (args[0] === '--') args.shift();
const { values } = parseArgs({ args, options: { source: { type: 'string' } }, strict: true, allowPositionals: false });
if (!values.source?.trim()) throw new Error('knowledge_source_required: use --source <directory>');
const state = await mkdtemp(path.join(tmpdir(), 'knowledge-audit-'));
try {
	const child = spawn('mise', ['exec', '--', 'bin/rails', 'hub:source:audit'], {
		cwd: fileURLToPath(new URL('../apps/hub-server/', import.meta.url)),
		stdio: 'inherit',
		env: { ...process.env, RAILS_ENV: 'development', HUB_SOURCE_ROOT: path.resolve(values.source),
			HUB_STATE_ROOT: state, HUB_OPERATOR_TOKEN: randomBytes(32).toString('hex'),
			SECRET_KEY_BASE: randomBytes(64).toString('hex'), MISE_AUTO_INSTALL: 'false',
			BUNDLE_FROZEN: 'true', BUNDLE_AUTO_INSTALL: 'false' }
	});
	process.exitCode = await new Promise((resolve, reject) => {
		child.once('error', reject);
		child.once('exit', (code) => resolve(code ?? 1));
	});
} finally {
	await rm(state, { recursive: true, force: true });
}
