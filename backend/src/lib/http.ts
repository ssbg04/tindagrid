import type { Context } from 'hono';
import type { z } from 'zod';
import { badRequest } from './errors.js';

function formatZodError(error: z.ZodError): { message: string; issues: z.ZodIssue[] } {
  const first = error.issues[0];
  return {
    message: first?.message || 'Invalid request payload',
    issues: error.issues,
  };
}

export async function parseJsonBody<T extends z.ZodTypeAny>(
  c: Context,
  schema: T,
): Promise<z.infer<T>> {
  let raw: unknown;
  try {
    raw = await c.req.json();
  } catch {
    throw badRequest('Invalid JSON request body.');
  }

  const parsed = schema.safeParse(raw);
  if (!parsed.success) {
    const { message, issues } = formatZodError(parsed.error);
    throw badRequest(message, issues);
  }
  return parsed.data;
}

export async function parseOptionalJsonBody<T extends z.ZodTypeAny>(
  c: Context,
  schema: T,
): Promise<z.infer<T>> {
  const text = await c.req.text();
  let raw: unknown = {};
  if (text.trim().length > 0) {
    try {
      raw = JSON.parse(text);
    } catch {
      throw badRequest('Invalid JSON request body.');
    }
  }

  const parsed = schema.safeParse(raw);
  if (!parsed.success) {
    const { message, issues } = formatZodError(parsed.error);
    throw badRequest(message, issues);
  }
  return parsed.data;
}

export function parseQuery<T extends z.ZodTypeAny>(c: Context, schema: T): z.infer<T> {
  const parsed = schema.safeParse(c.req.query());
  if (!parsed.success) {
    const { message, issues } = formatZodError(parsed.error);
    throw badRequest(message, issues);
  }
  return parsed.data;
}
