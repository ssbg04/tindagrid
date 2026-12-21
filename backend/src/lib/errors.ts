import type { ContentfulStatusCode } from 'hono/utils/http-status';

export class AppError extends Error {
  readonly statusCode: ContentfulStatusCode;
  readonly details?: unknown;

  constructor(statusCode: ContentfulStatusCode, message: string, details?: unknown) {
    super(message);
    this.name = 'AppError';
    this.statusCode = statusCode;
    this.details = details;
  }
}

export const badRequest = (message: string, details?: unknown) =>
  new AppError(400, message, details);

export const unauthorized = (message: string) => new AppError(401, message);

export const forbidden = (message: string) => new AppError(403, message);

export const notFound = (message: string) => new AppError(404, message);

export const conflict = (message: string) => new AppError(409, message);
