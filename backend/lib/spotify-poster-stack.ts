import * as cdk from "aws-cdk-lib";
import * as dynamodb from "aws-cdk-lib/aws-dynamodb";
import * as lambda from "aws-cdk-lib/aws-lambda";
import * as apigateway from "aws-cdk-lib/aws-apigateway";
import { Construct } from "constructs";
import * as path from "path";

export class SpotifyPosterStack extends cdk.Stack {
  constructor(scope: Construct, id: string, props?: cdk.StackProps) {
    super(scope, id, props);

    // DynamoDB Table
    const table = new dynamodb.Table(this, "SpotifyPosterTags", {
      tableName: "SpotifyPosterTags",
      partitionKey: { name: "tagId", type: dynamodb.AttributeType.STRING },
      billingMode: dynamodb.BillingMode.PAY_PER_REQUEST,
      removalPolicy: cdk.RemovalPolicy.DESTROY,
    });

    // Lambda Function
    const handler = new lambda.Function(this, "TagHandler", {
      runtime: lambda.Runtime.PYTHON_3_12,
      handler: "handler.lambda_handler",
      code: lambda.Code.fromAsset(path.join(__dirname, "..", "lambda")),
      environment: {
        TABLE_NAME: table.tableName,
        ALLOWED_ORIGIN: "",
      },
    });

    table.grantReadWriteData(handler);

    // API Gateway REST API
    const api = new apigateway.RestApi(this, "SpotifyPosterApi", {
      restApiName: "SpotifyPosterApi",
      deployOptions: { stageName: "prod" },
      defaultCorsPreflightOptions: {
        allowOrigins: ["https://spotifyposter.app"],
        allowMethods: ["GET", "PUT", "DELETE", "OPTIONS"],
        allowHeaders: [
          "Content-Type",
          "x-api-key",
        ],
      },
    });

    // /tags/{tagId} resource
    const tags = api.root.addResource("tags");
    const tagId = tags.addResource("{tagId}");

    const integration = new apigateway.LambdaIntegration(handler);

    tags.addMethod("GET", integration, { apiKeyRequired: true });

    tagId.addMethod("GET", integration, { apiKeyRequired: true });
    tagId.addMethod("PUT", integration, { apiKeyRequired: true });
    tagId.addMethod("DELETE", integration, { apiKeyRequired: true });

    // API Key + Usage Plan
    const apiKey = api.addApiKey("SpotifyPosterApiKey", {
      apiKeyName: "SpotifyPosterApiKey",
    });

    const usagePlan = api.addUsagePlan("SpotifyPosterUsagePlan", {
      name: "SpotifyPosterUsagePlan",
      throttle: {
        rateLimit: 10,
        burstLimit: 20,
      },
    });

    usagePlan.addApiStage({ stage: api.deploymentStage });
    usagePlan.addApiKey(apiKey);

    // Outputs
    new cdk.CfnOutput(this, "ApiUrl", {
      value: api.url.replace(/\/$/, ""),
      description: "API Gateway base URL",
    });

    new cdk.CfnOutput(this, "ApiKeyId", {
      value: apiKey.keyId,
      description: "API Key ID — retrieve value with: aws apigateway get-api-key --api-key <ID> --include-value",
    });
  }
}
