import { PrismaPg } from '@prisma/adapter-pg';
import { PrismaClient } from '@prisma/client';

let sharedClient: PrismaClient | null = null;

export function getDbClient(connectionString = process.env.DATABASE_URL): PrismaClient {
  if (!sharedClient) {
    const adapter = new PrismaPg({ connectionString });
    sharedClient = new PrismaClient({ adapter });
  }
  return sharedClient;
}

export async function disconnectDb(): Promise<void> {
  if (sharedClient) {
    await sharedClient.$disconnect();
    sharedClient = null;
  }
}

export type DatabaseClient = PrismaClient;
