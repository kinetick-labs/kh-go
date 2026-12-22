import { WorkingDirectoryService as NativeWorkingDirectory } from '/opt/kh/node_modules/@kinetick-labs/kh-working-directory/lib/index.js';
export { WorkingDirectoryError } from '/opt/kh/node_modules/@kinetick-labs/kh-working-directory/lib/index.js';

export class WorkingDirectoryService extends NativeWorkingDirectory {
  get(session) {
    const cwd = super.get(session);
    return globalThis[Symbol.for('dsh.go.direct')]?.toHost(cwd) ?? cwd;
  }
}

export default WorkingDirectoryService;
