#!/usr/bin/env node
import "source-map-support/register";
import * as cdk from "aws-cdk-lib";
import { SpotifyPosterStack } from "../lib/spotify-poster-stack";

const app = new cdk.App();
new SpotifyPosterStack(app, "SpotifyPosterStack");
