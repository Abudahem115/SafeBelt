/**
 * Ambient type declarations for Supabase Edge Functions in VS Code / IDE.
 * Prevents false-positive Node.js TypeScript errors when editing Deno edge functions.
 */

declare const Deno: {
  env: {
    get(key: string): string | undefined;
  };
  serve?: any;
};

declare module 'https://*' {
  export const serve: any;
  export const createClient: any;
  const content: any;
  export default content;
}

declare module 'npm:*' {
  const content: any;
  export default content;
}

declare module 'jsr:*' {
  const content: any;
  export default content;
}
