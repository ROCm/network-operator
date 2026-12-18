/*
Copyright (c) Advanced Micro Devices, Inc. All rights reserved.

Licensed under the Apache License, Version 2.0 (the \"License\");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

     http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an \"AS IS\" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/

package config

import (
	. "github.com/onsi/ginkgo/v2"
	. "github.com/onsi/gomega"
	v1 "k8s.io/api/core/v1"
	"sigs.k8s.io/controller-runtime/pkg/cache"
)

var _ = Describe("ManagerOptions", func() {
	cfg := Config{
		HealthProbeBindAddress: ":8081",
		MetricsBindAddress:     ":8080",
		LeaderElection: LeaderElection{
			Enabled:    true,
			ResourceID: "amd-network-operator",
		},
	}

	It("limits the Secret cache to the operator namespace", func() {
		opts := cfg.ManagerOptions("kube-amd-network")

		Expect(opts.Cache.ByObject).To(HaveLen(1))
		for obj, byObject := range opts.Cache.ByObject {
			Expect(obj).To(BeAssignableToTypeOf(&v1.Secret{}))
			Expect(byObject.Namespaces).To(Equal(map[string]cache.Config{"kube-amd-network": {}}))
		}
	})

	It("keeps the cache cluster-wide when the operator namespace is unknown", func() {
		opts := cfg.ManagerOptions("")

		Expect(opts.Cache.ByObject).To(BeEmpty())
	})

	It("keeps the existing manager settings", func() {
		opts := cfg.ManagerOptions("kube-amd-network")

		Expect(opts.HealthProbeBindAddress).To(Equal(":8081"))
		Expect(opts.LeaderElection).To(BeTrue())
		Expect(opts.LeaderElectionID).To(Equal("amd-network-operator"))
		Expect(opts.Metrics.BindAddress).To(Equal(":8080"))
	})
})
