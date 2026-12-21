import { PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import type { AppConfig } from '../config/env.js';

export interface PresignedUploadResult {
  uploadUrl: string;
  publicUrl: string;
  fileKey: string;
}

export interface R2Storage {
  getPresignedUploadUrl(
    fileKey: string,
    contentType?: string,
    expiresIn?: number,
  ): Promise<PresignedUploadResult>;
}

export function createR2Storage(config: AppConfig): R2Storage {
  const accountId = config.CLOUDFLARE_R2_ACCOUNT_ID;
  const accessKeyId = config.CLOUDFLARE_R2_ACCESS_KEY_ID;
  const secretAccessKey = config.CLOUDFLARE_R2_SECRET_ACCESS_KEY;
  const bucketName = config.CLOUDFLARE_R2_BUCKET_NAME || 'tindagrid-storefronts';
  const publicBaseUrl = config.CLOUDFLARE_R2_PUBLIC_URL.replace(/\/+$/, '');

  let s3Client: S3Client | null = null;
  if (accountId && accessKeyId && secretAccessKey) {
    s3Client = new S3Client({
      region: 'auto',
      endpoint: `https://${accountId}.r2.cloudflarestorage.com`,
      credentials: {
        accessKeyId,
        secretAccessKey,
      },
    });
    console.info('[R2] Cloudflare R2 Storage client initialized.');
  } else {
    console.warn('[R2] Cloudflare R2 credentials missing; presigned uploads will use fallback.');
  }

  return {
    async getPresignedUploadUrl(
      fileKey: string,
      contentType = 'image/webp',
      expiresIn = 300,
    ): Promise<PresignedUploadResult> {
      if (!s3Client) {
        throw new Error('Cloudflare R2 Storage is not configured with valid credentials.');
      }

      const command = new PutObjectCommand({
        Bucket: bucketName,
        Key: fileKey,
        ContentType: contentType,
      });

      const uploadUrl = await getSignedUrl(s3Client, command, { expiresIn });
      const publicUrl = publicBaseUrl
        ? `${publicBaseUrl}/${fileKey}`
        : uploadUrl.split('?')[0];

      return {
        uploadUrl,
        publicUrl,
        fileKey,
      };
    },
  };
}
