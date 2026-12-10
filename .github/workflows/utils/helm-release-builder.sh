#!/usr/bin/env bash
# -------------------------------------------------------------------------------------
#
# Copyright (c) 2026, Choreo Labs LLC. (https://choreolabs.com).
#
# Choreo Labs licenses this file to you under the Apache License,
# Version 2.0 (the "License"); you may not use this file except
# in compliance with the License.
# You may obtain a copy of the License at
#
# http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing,
# software distributed under the License is distributed on an
# "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
# KIND, either express or implied.  See the License for the
# specific language governing permissions and limitations
# under the License.
#
# --------------------------------------------------------------------------------------

# Releases the Helm chart at install/helm. It creates the release v<version>-helm of the chart version in
# Chart.yaml, then raises the patch number of that version for the next release and pushes the change to
# main. gh reads its token from GH_TOKEN.

set -e
set -o pipefail

if [ "$#" -ne 3 ] || ! [ -d "$3" ]; then
  echo "Error: Invalid or insufficient arguments!" >&2
  echo "Usage: bash $0 <GITHUB_USERNAME> <GITHUB_USER_EMAIL> <PRODUCT_REPO_DIR>" >&2
  exit 1
fi

command -v gh >/dev/null 2>&1 || { echo >&2 "Error: $0 requires 'gh' to call the GitHub APIs. Aborting as not found."; exit 1; }

GIT_USERNAME=$1
GIT_EMAIL=$2
WORK_DIR=$3
CHART_YAML="${WORK_DIR}/install/helm/Chart.yaml"

# Only the version line: appVersion also ends with "version:".
TAG_VERSION=$(sed -n -E 's/^version:[[:space:]]*"?([^"[:space:]]+)"?[[:space:]]*$/\1/p' "${CHART_YAML}")

# The next version raises the patch number, so the chart version must be MAJOR.MINOR.PATCH, with no
# pre-release suffix such as -beta.
if ! [[ "${TAG_VERSION}" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
  echo "Error: The chart version '${TAG_VERSION}' in ${CHART_YAML} is not MAJOR.MINOR.PATCH." >&2
  exit 1
fi
NEW_TAG_VERSION="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.$((BASH_REMATCH[3] + 1))"
RELEASE_SHA=$(git -C "${WORK_DIR}" rev-parse HEAD)

echo "CURRENT_TAG_VERSION=${TAG_VERSION}" >> "${GITHUB_OUTPUT:-/dev/null}"

TAG="v${TAG_VERSION}-helm"
TAG_NAME="helm-identity-customer-data-service-${TAG}"
echo "Release tag: ${TAG}"
echo "Next chart version: ${NEW_TAG_VERSION}"

gh release create --target "${RELEASE_SHA}" --latest=false --title "${TAG_NAME}" -n "" "${TAG}"

git -C "${WORK_DIR}" config user.email "${GIT_EMAIL}"
git -C "${WORK_DIR}" config user.name "${GIT_USERNAME}"
git -C "${WORK_DIR}" pull

MAIN_VERSION=$(sed -n -E 's/^version:[[:space:]]*"?([^"[:space:]]+)"?[[:space:]]*$/\1/p' "${CHART_YAML}")
if [ "${MAIN_VERSION}" != "${TAG_VERSION}" ]; then
  echo "The chart version on main is already ${MAIN_VERSION}. It is not raised to ${NEW_TAG_VERSION}."
  exit 0
fi

sed -i -E "s/^version:[[:space:]]*\"?${TAG_VERSION//./\\.}\"?[[:space:]]*$/version: ${NEW_TAG_VERSION}/" "${CHART_YAML}"
git -C "${WORK_DIR}" add "${CHART_YAML}"
git -C "${WORK_DIR}" commit -m "Update Chart version to - v${NEW_TAG_VERSION}"
git -C "${WORK_DIR}" push
